package app.tether.link

import org.junit.Assert.*
import org.junit.Test

class WakeRecoveryTest {
    @Test fun turningOffThenOffKeepsLastVerifiedPeerAndRestartsBudget() {
        val r = WakeRecovery<String>()
        r.verified("phone")
        repeat(2) { r.takeDirectAttempt() }
        repeat(2) { r.stop(radioOff = true) }
        assertEquals("phone", r.peer)
        repeat(2) { assertTrue(r.takeDirectAttempt()) }
        assertFalse(r.takeDirectAttempt())
        r.stop(radioOff = false)
        assertNull(r.peer)
    }

    @Test fun radioCycleDoesNotInventOrRestoreAForgottenPeer() {
        val r = WakeRecovery<String>()
        r.stop(true)
        assertNull(r.peer)
        r.verified("first")
        r.verified("second")
        r.stop(true)
        assertEquals("second", r.peer)
        r.stop(false)
        r.stop(true)
        assertNull(r.peer)
    }

    @Test fun failedAttemptsKeepDiscoveryAndDirectRetriesAlive() {
        val r = WakeRecovery<String>()
        repeat(2) { assertTrue(r.takeDirectAttempt()) }
        for (window in listOf(10000L, 30000L, 60000L, 120000L, 120000L)) {
            assertFalse(r.takeDirectAttempt())
            assertEquals(window, r.scanMillis)
            r.scanExpired()
            assertTrue(r.takeDirectAttempt())
        }
    }

    @Test fun verifiedPeerResetsDelayAndAttemptBudget() {
        val r = WakeRecovery<String>()
        repeat(8) { r.scanExpired() }
        r.verified("phone")
        assertEquals(10000L, r.scanMillis)
        repeat(2) { assertTrue(r.takeDirectAttempt()) }
        assertFalse(r.takeDirectAttempt())
    }
}
