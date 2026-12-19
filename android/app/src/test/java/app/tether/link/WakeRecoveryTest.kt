package app.tether.link

import org.junit.Assert.*
import org.junit.Test

class WakeRecoveryTest {
    @Test fun healthMeasuresOnlyCompleteOutages() {
        val t = HealthTimer()
        assertNull(t.update(false, 1))
        assertNull(t.update(true, 4))
        assertNull(t.update(true, 10))
        assertEquals(4L,t.since)
        assertEquals(-1L,t.update(false,40))
        assertNull(t.update(false,80))
        assertEquals(60L,t.update(true,100))
    }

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

    @Test fun timeoutScansFirstThenProbesHiddenPhone() {
        for (status in listOf(8, 147)) {
            val r = WakeRecovery<String>()
            r.verified("old")
            r.lost(status)
            assertFalse(r.takeDirectAttempt())
            assertEquals(2000L, r.scanMillis)
            r.scanExpired()
            assertTrue(r.takeDirectAttempt())
            assertFalse(r.takeDirectAttempt())
            assertEquals(10000L, r.scanMillis)
            r.verified("fresh")
            assertEquals("fresh", r.peer)
            assertFalse(r.fastDiscovery)
        }
    }
    @Test fun timeoutNeverCarriesAcrossStopOrTrustReset() {
        val r = WakeRecovery<String>()
        r.lost(8)
        assertFalse(r.fastDiscovery)
        r.verified("phone")
        r.lost(22)
        assertTrue(r.takeDirectAttempt())
        r.lost(8)
        r.stop(true)
        assertFalse(r.fastDiscovery)
        assertTrue(r.takeDirectAttempt())
        r.lost(8)
        r.stop(false)
        assertNull(r.peer)
        assertFalse(r.fastDiscovery)
    }
}
