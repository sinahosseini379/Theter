package app.tether.link

import java.net.*
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/** Only downstream PAN and hotspot addresses, never wildcard, upstream Wi-Fi or cellular. */
internal class PanTcp(private val hub: Hub) {
    companion object {
        const val PORT = 41783
        fun sameSubnet(local: Inet4Address, other: InetAddress, prefix: Int): Boolean {
            if (other !is Inet4Address || !other.isSiteLocalAddress || prefix !in 8..30) return false
            val mask = -1 shl (32-prefix)
            fun int(a: InetAddress) = java.nio.ByteBuffer.wrap(a.address).int
            return ((int(local) xor int(other)) and mask) == 0
        }
    }
    private val active = AtomicBoolean()
    private val listeners = ConcurrentHashMap<String,ServerSocket>()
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
        val endpoints = hub.share.tetherAddresses().filter { (name,_) ->
            name.matches(Regex("(bt-pan|bnep|swlan|softap|ap_br_\\w+|ap)\\d*"))
        }.sortedBy { if (it.first.startsWith("bt") || it.first.startsWith("bnep")) 1 else 0 }
        val wanted = endpoints.map { it.second }.toSet()
        listeners.keys.filter { it !in wanted }.forEach { remove(it) }
        for ((iface,host) in endpoints) {
            if (listeners[host]?.isClosed == false) continue
            val ip = InetAddress.getByName(host) as? Inet4Address ?: continue
            if (!ip.isSiteLocalAddress) continue
            val prefix = NetworkInterface.getByName(iface)?.interfaceAddresses?.firstOrNull { it.address == ip }?.networkPrefixLength?.toInt() ?: continue
            if (prefix !in 8..30) continue
            val server = ServerSocket()
            try {
                server.reuseAddress = true
                server.bind(InetSocketAddress(ip, PORT), 4)
            } catch (e: Exception) { server.close(); LinkLog.add("S8 v9: bind failed on " + iface); continue }
            listeners[host] = server
            LinkLog.add("S8 v9: TCP listening on " + iface)
            Thread({
                try {
                    while (active.get() && !server.isClosed) {
                        val socket = server.accept()
                        synchronized(this) {
                            if (!active.get() || listeners[host] !== server || sockets.size >= 6 || !sameSubnet(ip, socket.inetAddress, prefix)) {
                                socket.close()
                            } else {
                                sockets.add(socket)
                                runCatching {
                                    socket.tcpNoDelay = true
                                    socket.keepAlive = true
                                    hub.onTransport(PanTransport(socket) { sockets.remove(socket) })
                                }.onFailure { sockets.remove(socket); socket.close() }
                            }
                        }
                    }
                } catch (_: java.io.IOException) { } finally { runCatching { server.close() } }
            }, "pan-accept").apply { isDaemon = true; start() }
        }
        hosts = endpoints.map { it.second }.distinct().filter { listeners[it]?.isClosed == false }.take(3).joinToString(",")
    }
    private fun remove(host: String) {
        listeners.remove(host)?.let { runCatching { it.close() } }
        sockets.filter { it.localAddress.hostAddress == host }.forEach { runCatching { it.close() } }
    }
    @Synchronized fun stop() {
        active.set(false)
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
