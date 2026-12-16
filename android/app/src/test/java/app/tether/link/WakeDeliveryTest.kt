package app.tether.link

import org.junit.Assert.*
import org.junit.Test

class WakeDeliveryTest {
    @Test fun reconnectRejectsLateReceipt() {
        val q = WakeDelivery()
        q.enqueue()
        q.begin(byteArrayOf(1), true)
        q.written()
        assertTrue(q.pending)
        q.disconnected()
        assertTrue(q.pending)
        assertFalse(q.inFlight)
        q.begin(byteArrayOf(2), true)
        assertFalse(q.confirm(byteArrayOf(1)))
        q.written()
        assertTrue(q.pending)
        assertTrue(q.confirm(byteArrayOf(2)))
        assertFalse(q.pending)
    }

    @Test fun receiptCanPrecedeWriteAndNewerUpdatesArePreserved() {
        val q = WakeDelivery()
        q.enqueue()
        q.begin(byteArrayOf(1), true)
        assertTrue(q.confirm(byteArrayOf(1)))
        assertTrue(q.inFlight)
        repeat(5) { q.enqueue() }
        q.written()
        assertTrue(q.pending)
        assertFalse(q.inFlight)
        q.begin(byteArrayOf(3), true)
        q.written()
        q.confirm(byteArrayOf(3))
        assertFalse(q.pending)
    }

    @Test fun legacyAndExplicitStop() {
        val q = WakeDelivery()
        q.enqueue()
        q.begin(byteArrayOf(5), false)
        q.written()
        assertFalse(q.pending)
        q.enqueue()
        q.begin(byteArrayOf(6), true)
        q.clear()
        assertFalse(q.pending)
        assertFalse(q.confirm(byteArrayOf(6)))
    }
}
