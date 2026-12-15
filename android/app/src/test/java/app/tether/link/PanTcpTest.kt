package app.tether.link
import org.junit.Assert.*
import org.junit.Test
import java.net.*
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class PanTcpTest {
    @Test fun subnetFilter() {
        val a = InetAddress.getByName("192.168.44.1") as Inet4Address
        assertTrue(PanTcp.sameSubnet(a, InetAddress.getByName("192.168.44.2"),24))
        assertFalse(PanTcp.sameSubnet(a, InetAddress.getByName("192.168.45.1"),24))
        assertFalse(PanTcp.sameSubnet(a, InetAddress.getByName("192.168.44.2"),0))
        assertFalse(PanTcp.sameSubnet(a, InetAddress.getByName("127.0.0.1"),24))
    }
    @Test fun streamAndShutdown() {
        ServerSocket(0,1,InetAddress.getLoopbackAddress()).use { server ->
            Socket(server.inetAddress,server.localPort).use { client ->
                client.soTimeout=3000
                val done = CountDownLatch(1)
                val transport = PanTransport(server.accept()) {}
                transport.start({b,n -> transport.write(b.copyOf(n))},{done.countDown()})
                val b = ByteArray(64000) { it.toByte() }
                client.getOutputStream().write(b)
                val received = ByteArray(b.size)
                java.io.DataInputStream(client.getInputStream()).readFully(received)
                assertArrayEquals(b, received)
                client.shutdownOutput()
                assertTrue(done.await(3,TimeUnit.SECONDS))
                transport.close()
            }
        }
    }
}
