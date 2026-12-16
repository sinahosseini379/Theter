package app.tether.link

import org.junit.Assert.*
import org.junit.Test

class ReverseProofTest {
    @Test fun proofMatchesPhoneAndIsSeparateFromGateway() {
        val secret = ByteArray(32) { it.toByte() }
        val nonce = ByteArray(16) { (it + 32).toByte() }
        val proof = RoutePacket.reverseProof(secret, nonce)
        assertEquals(48, proof.size)
        assertArrayEquals(nonce, proof.copyOf(16))
        assertEquals("202122232425262728292a2b2c2d2e2fec9e6560d2818fd4eba29ebfc4f024ce47619e61bae5535c879f4d1273dcf19c", proof.joinToString("") { "%02x".format(it) })
        assertFalse(proof.contentEquals(RoutePacket.challenge(secret, nonce)))
        nonce[0]++
        assertFalse(proof.contentEquals(RoutePacket.reverseProof(secret, nonce)))
    }
}
