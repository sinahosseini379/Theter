package app.tether.link

import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import app.tether.TetherApp
import java.net.*
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/** Pairing and control only. ShareProxy stays restricted to tethered clients. */
internal class PanTcp(private val app: TetherApp) {
    internal data class Endpoint(val iface: String, val ip: Inet4Address, val prefix: Int, val network: Long? = null)

    companion object {
        const val PORT = 41783
        const val PREF_WIFI = "s8_shared_wifi"

        fun wifiEndpoint(enabled: Boolean, wifi: Boolean, vpn: Boolean, cellular: Boolean,
                         iface: String?, address: InetAddress, prefix: Int, network: Long): Endpoint? {
            if (!enabled || !wifi || vpn || cellular || iface.isNullOrBlank()) return null
            if (address !is Inet4Address || !address.isSiteLocalAddress || prefix !in 8..30) return null
            return Endpoint(iface, address, prefix, network)
        }
        fun sameSubnet(local: Inet4Address, other: InetAddress, prefix: Int): Boolean {
            if (other !is Inet4Address || !other.isSiteLocalAddress || prefix !in 8..30) return false
            val mask = -1 shl (32-prefix)
            fun int(a: InetAddress) = java.nio.ByteBuffer.wrap(a.address).int
            return ((int(local) xor int(other)) and mask) == 0
        }
    }
    @Suppress("DEPRECATION")
    private fun wifiEndpoints(): List<Endpoint> {
        val enabled = app.prefs.getBoolean(PREF_WIFI, false)
        if (!enabled) return emptyList()
        val cm = app.getSystemService(ConnectivityManager::class.java)
        // Wi-Fi can be local-only while mobile data is the default network.
        return cm.allNetworks.flatMap { network ->
            val caps = cm.getNetworkCapabilities(network) ?: return@flatMap emptyList()
            val link = cm.getLinkProperties(network) ?: return@flatMap emptyList()
            link.linkAddresses.mapNotNull { address ->
                wifiEndpoint(enabled, caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI),
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN),
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR),
                    link.interfaceName, address.address, address.prefixLength, network.networkHandle)
            }
        }
    }

    val hints = RouteHints(app)
    private val active = AtomicBoolean()
    private val listeners = ConcurrentHashMap<Endpoint, ServerSocket>()
    private val sockets = ConcurrentHashMap.newKeySet<Socket>()
    @Volatile var hosts = ""; private set
    fun start() {
        if (!active.compareAndSet(false,true)) return
        Thread({
            while (active.get()) {
                runCatching { refresh() }.onFailure { LinkLog.add("S8 v9: TCP refresh " + it.javaClass.simpleName) }
                Thread.sleep(2000)
            }
        }, "pan-listeners").apply { isDaemon = true; start() }
    }
    @Synchronized private fun refresh() {
        if (!active.get()) return
        val tethered = app.hub.share.tetherAddresses().mapNotNull { (iface, host) ->
            if (!iface.matches(Regex("(bt-pan|bnep|swlan|softap|ap_br_\\w+|ap)\\d*"))) return@mapNotNull null
            val ip = InetAddress.getByName(host) as? Inet4Address ?: return@mapNotNull null
            val prefix = runCatching { NetworkInterface.getByName(iface)?.interfaceAddresses
                ?.firstOrNull { it.address == ip }?.networkPrefixLength?.toInt() }.getOrNull()
                ?: return@mapNotNull null
            if (!ip.isSiteLocalAddress || prefix !in 8..30) return@mapNotNull null
            Endpoint(iface, ip, prefix)
        }.sortedBy { it.iface.startsWith("bt") || it.iface.startsWith("bnep") }
        val wifi = runCatching { wifiEndpoints() }.getOrDefault(emptyList())
        val endpoints = (wifi + tethered).distinctBy { it.ip }.take(3)
        // Rebind even when a new router assigns the same IP with a different subnet.
        listeners.keys.filter { it !in endpoints }.forEach { remove(it) }
        for (endpoint in endpoints) {
            if (listeners[endpoint]?.isClosed == false) continue
            val (iface, ip, prefix) = endpoint
            val server = ServerSocket()
            try {
                server.reuseAddress = true
                server.bind(InetSocketAddress(ip, PORT), 4)
            } catch (e: Exception) { server.close(); LinkLog.add("S8 v9: bind failed on " + iface); continue }
            listeners[endpoint] = server
            LinkLog.add("S8 v9: TCP listening on " + iface)
            Thread({
                try {
                    while (active.get() && !server.isClosed) {
                        val socket = server.accept()
                        synchronized(this) {
                            if (!active.get() || listeners[endpoint] !== server || sockets.size >= 6 || !sameSubnet(ip, socket.inetAddress, prefix)) {
                                socket.close()
                            } else {
                                sockets.add(socket)
                                runCatching {
                                    socket.tcpNoDelay = true
                                    socket.keepAlive = true
                                    app.hub.onTransport(PanTransport(socket) { sockets.remove(socket) })
                                }.onFailure { sockets.remove(socket); socket.close() }
                            }
                        }
                    }
                } catch (_: java.io.IOException) { } finally { runCatching { server.close() } }
            }, "pan-accept").apply { isDaemon = true; start() }
        }
        val bound = endpoints.filter { listeners[it]?.isClosed == false }
        hosts = bound.joinToString(",") { it.ip.hostAddress!! }
        hints.update(bound)
    }
    private fun remove(endpoint: Endpoint) {
        listeners.remove(endpoint)?.let { runCatching { it.close() } }
        sockets.filter { it.localAddress == endpoint.ip }.forEach { runCatching { it.close() } }
    }
    @Synchronized fun stop() {
        active.set(false)
        hints.unregister()
        hosts = ""
        listeners.keys.toList().forEach { remove(it) }
        sockets.forEach { runCatching { it.close() } }
    }
}

internal class PanTransport(private val socket: Socket, private val release: () -> Unit) : Transport {
    override val label = "tcp"
    override val address = socket.inetAddress.hostAddress!!
    val local = socket.localAddress
    val peer = socket.inetAddress
    private val stopped = AtomicBoolean()
    override fun start(onBytes: (ByteArray,Int) -> Unit, onClosed: () -> Unit) {
        Thread({
            try {
                val buf = ByteArray(16384)
                val input = socket.getInputStream()
                while (!stopped.get()) {
                    val n = input.read(buf)
                    if (n < 0) break
                    if (n > 0) onBytes(buf,n)
                }
            } catch (_: java.io.IOException) { } finally { close(); onClosed() }
        }, "pan-rx").apply { isDaemon = true; start() }
    }
    override fun write(bytes: ByteArray) { socket.getOutputStream().write(bytes) }
    override fun close() {
        if (stopped.compareAndSet(false,true)) { runCatching { socket.close() }; release() }
    }
}
