package app.tether.link

import android.net.Network
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import app.tether.TetherApp
import app.tether.core.P256
import java.net.Inet4Address
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetSocketAddress
import javax.crypto.Mac
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.spec.SecretKeySpec

/** One fixed-size encrypted address list per paired client. Never advertise tokens or static IDs. */
internal object RoutePacket {
    // A hotspot is the iPhone's gateway. Authenticate a fresh challenge before answering it.
    fun challenge(secret: ByteArray, nonce: ByteArray): ByteArray {
        val key = MessageDigest.getInstance("SHA-256").digest("Theter.gateway.v17".toByteArray() + secret)
        return nonce + Mac.getInstance("HmacSHA256").run {
            init(SecretKeySpec(key, "HmacSHA256"))
            doFinal(nonce)
        }
    }

    fun reverseProof(secret: ByteArray, nonce: ByteArray): ByteArray {
        require(nonce.size == 16)
        val domain = "BLE".toByteArray()
        val signed = challenge(secret, domain + nonce)
        return signed.copyOfRange(domain.size, signed.size)
    }

    fun seal(secret: ByteArray, addresses: List<Inet4Address>): ByteArray {
        val key = MessageDigest.getInstance("SHA-256").digest("Theter.routes.v16".toByteArray() + secret)
        val plain = ByteArray(12)
        addresses.take(3).forEachIndexed { i, ip -> ip.address.copyInto(plain, 4 * i) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.iv + cipher.doFinal(plain)
    }
}

internal class RouteHints(private val app: TetherApp) {
    @Volatile var packet = byteArrayOf()
        private set
    @Volatile private var responses = emptyList<Pair<ByteArray, ByteArray>>()
    private var gateway: DatagramSocket? = null
    fun reverseSecret(proof: ByteArray): ByteArray? {
        val nonce = proof.copyOf(16)
        return responses.firstOrNull { MessageDigest.isEqual(RoutePacket.reverseProof(it.first, nonce), proof) }?.first
    }

    fun reverseFrame(secret: ByteArray): ByteArray? {
        if (responses.none { it.first.contentEquals(secret) }) return null
        return RoutePacket.seal(secret, previous.map { it.ip })
    }

    @Volatile private var previous = emptyList<PanTcp.Endpoint>()
    private var clients = emptyList<String>()
    private val nsd by lazy { app.getSystemService(NsdManager::class.java) }
    @Volatile private var registration: NsdManager.RegistrationListener? = null

    fun update(endpoints: List<PanTcp.Endpoint>) {
        val paired = app.keys.centrals().take(12)
        val ids = paired.map { it.id }
        if (previous != endpoints || clients != ids) {
            val addresses = endpoints.map { it.ip }
            responses = paired.mapNotNull { client ->
                runCatching {
                    val secret = P256.ecdh(app.keys.staticPrivate, client.key)
                    secret to RoutePacket.seal(secret, addresses)
                }.onFailure { LinkLog.add("S8: route key unavailable") }.getOrNull()
            }
            packet = responses.fold(byteArrayOf()) { bytes, entry -> bytes + entry.second }
            previous = endpoints
            clients = ids
            unregister()
            LinkService.running?.peripheral?.wakeSubscribers()
        }
        if (gateway?.isClosed != false && responses.isNotEmpty()) {
            endpoints.firstOrNull { it.network == null && !it.iface.startsWith("bt") && !it.iface.startsWith("bnep") }
                ?.let { endpoint -> runCatching { listen(endpoint) }.onFailure { LinkLog.add("S8: hotspot discovery unavailable") } }
        }
        // Scope Bonjour to the selected shared Wi-Fi. Hotspot discovery works over BLE.
        val handle = endpoints.firstOrNull { it.network != null }?.network ?: return
        if (Build.VERSION.SDK_INT < 33 || registration != null || packet.isEmpty()) return
        val info = NsdServiceInfo().apply {
            // Some Bonjour clients receive the service name before the TXT record.
            serviceName = "S8-" + android.util.Base64.encodeToString(responses.first().second,
                android.util.Base64.NO_WRAP or android.util.Base64.NO_PADDING or android.util.Base64.URL_SAFE)
            serviceType = "_theter._tcp"
            port = PanTcp.PORT
            network = Network.fromNetworkHandle(handle)
            packet.asList().chunked(120).forEachIndexed { i, bytes ->
                setAttribute("r$i", android.util.Base64.encodeToString(bytes.toByteArray(), android.util.Base64.NO_WRAP))
            }
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onRegistrationFailed(info: NsdServiceInfo, code: Int) {
                if (registration === this) registration = null
            }
            override fun onServiceRegistered(info: NsdServiceInfo) {
                if (registration !== this) runCatching { nsd.unregisterService(this) }
            }
            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, code: Int) {}
        }
        registration = listener
        runCatching { nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener) }
            .onFailure { registration = null }
    }

    private fun listen(endpoint: PanTcp.Endpoint) {
        val socket = DatagramSocket(InetSocketAddress(endpoint.ip, PanTcp.PORT))
        gateway = socket
        Thread({
            socket.use {
                val buf = ByteArray(49)
                var last = 0L
                while (!socket.isClosed) {
                    val req = DatagramPacket(buf, buf.size)
                    try {
                        socket.receive(req)
                        if (req.length != 48 || !PanTcp.sameSubnet(endpoint.ip, req.address, endpoint.prefix)) continue
                        val now = android.os.SystemClock.elapsedRealtime()
                        if (now - last < 100) continue
                        last = now
                        val nonce = buf.copyOf(16)
                        val query = buf.copyOf(48)
                        val reply = responses.firstOrNull { entry ->
                            MessageDigest.isEqual(query, RoutePacket.challenge(entry.first, nonce))
                        }?.second ?: continue
                        socket.send(DatagramPacket(reply, reply.size, req.socketAddress))
                    } catch (_: java.io.IOException) { break }
                }
            }
        }, "s8-hotspot").apply { isDaemon = true; start() }
    }

    fun unregister() {
        gateway?.close()
        gateway = null
        val old = registration ?: return
        registration = null
        runCatching { nsd.unregisterService(old) }
    }
}
