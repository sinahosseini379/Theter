package app.tether.link

import android.os.SystemClock
import android.util.Base64
import app.tether.core.Message
import org.json.JSONObject
import java.net.*
import java.nio.ByteBuffer
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

// New random key per authenticated offer. Prefix separates directions, counter never reused.
internal class VoiceBox(key: ByteArray, private val direction: Int = 1) {
    private val secret = SecretKeySpec(key, "AES")
    private var tx = 0L
    private var rx = 0L
    @Synchronized fun seal(frame: ByteArray): ByteArray {
        val nonce = ByteBuffer.allocate(12).putInt(direction).putLong(++tx).array()
        return nonce + Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.ENCRYPT_MODE, secret, GCMParameterSpec(128, nonce)); doFinal(frame)
        }
    }
    @Synchronized fun open(packet: ByteArray): ByteArray? {
        if (packet.size !in 29..1500) return null
        val h = ByteBuffer.wrap(packet)
        if (h.int != 3 - direction) return null
        val n = h.long
        if (n <= rx) return null
        val plain = runCatching { Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.DECRYPT_MODE, secret, GCMParameterSpec(128, packet.copyOf(12)))
            doFinal(packet, 12, packet.size - 12)
        } }.getOrNull() ?: return null
        rx = n
        return plain
    }
}

internal class LanVoice(private val owner: Connection, private val receive: (ByteArray) -> Unit) {
    private val key = ByteArray(32).also { SecureRandom().nextBytes(it) }
    private val box = VoiceBox(key)
    @Volatile private var udp: DatagramSocket? = null
    @Volatile private var remote: SocketAddress? = null
    @Volatile private var seen = -10000L
    val ready get() = udp != null && remote != null && SystemClock.elapsedRealtime() - seen < 3500L

    fun start() {
        Thread({
            try {
                val candidates = NetworkInterface.getNetworkInterfaces().toList()
                    .filter { it.isUp && it.name.matches(Regex("(swlan|softap|ap_br_\\w+|ap|bt-pan|bnep|wlan)\\d*")) }
                    .sortedBy { when { it.name.startsWith("wlan") -> 2; it.name.startsWith("bt") || it.name.startsWith("bnep") -> 1; else -> 0 } }
                val tcp = owner.transport as? PanTransport
                val ip = tcp?.local ?: candidates.flatMap { it.inetAddresses.toList() }.firstOrNull { it is Inet4Address && it.isSiteLocalAddress }
                if (ip == null) { LinkLog.add("S8 v10: no private Wi-Fi or PAN address"); return@Thread }
                val s = DatagramSocket(0, ip)
                udp = s
                // DSCP EF is a hint. Continue if the network ignores or rejects it.
                runCatching { s.trafficClass = 0xb8 }
                if (!owner.isUp) return@Thread
                owner.sendUrgent(Message("s8.offer", JSONObject().put("ip", ip.hostAddress).put("port", s.localPort)
                    .put("key", Base64.encodeToString(key, Base64.NO_WRAP))))
                LinkLog.add("S8 v10: UDP offered on " + NetworkInterface.getByInetAddress(ip)?.name)
                val buf = ByteArray(1501)
                while (owner.isUp && !s.isClosed) {
                    val p = DatagramPacket(buf, buf.size)
                    s.receive(p)
                    if (!p.address.isSiteLocalAddress || (tcp != null && tcp.peer != p.address)) continue
                    val data = box.open(buf.copyOf(p.length)) ?: continue
                    when (data[0].toInt()) {
                        0 -> sendPacket(byteArrayOf(1), p.socketAddress)
                        2, 3 -> {
                            if (!ready) LinkLog.add("S8 v10: authenticated UDP ready")
                            remote = p.socketAddress
                            seen = SystemClock.elapsedRealtime()
                            if (data[0].toInt() == 3 && data.size > 3 && owner.isUp) receive(data.copyOfRange(1, data.size))
                        }
                    }
                }
            } catch (e: Exception) {
                if (owner.isUp) LinkLog.add("S8 v10: UDP stopped " + e.javaClass.simpleName)
            } finally { close() }
        }, "s8-voice").apply { isDaemon = true; start() }
    }
    @Synchronized private fun sendPacket(data: ByteArray, peer: SocketAddress): Boolean {
        val s = udp ?: return false
        val packet = box.seal(data)
        s.send(DatagramPacket(packet, packet.size, peer))
        return true
    }
    fun audio(data: ByteArray): Boolean {
        val peer = remote ?: return false
        if (!ready) return false
        return runCatching { sendPacket(byteArrayOf(3) + data, peer) }.getOrDefault(false)
    }
    fun close() { udp?.close(); udp = null }
}
