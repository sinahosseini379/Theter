package app.tether.link

import org.junit.Assert.*
import org.junit.Test

class UplinkRepairTest {
    private fun frame(i: Int) = byteArrayOf(1, (i ushr 8).toByte(), i.toByte(), 42)
    private fun pair(i: Int) = byteArrayOf(4, 0, 4) + frame(i - 1) + frame(i)
    @Test fun rejectsStaleOrInconsistentRedundancy() {
        val rx = UplinkRepair()
        val out = mutableListOf<Int>()
        for (i in listOf(1, 7, 14, 17)) {
            val p = pair(i)
            if (i == 17) p[5] = 10
            rx.accept(p) { out.add(it[2].toInt()) }
        }
        assertEquals(listOf(1,6,7,14,17), out)
    }
    @Test fun recoversSingleLossAndWrapWithoutDuplication() {
        val rx = UplinkRepair()
        val result = mutableListOf<Int>()
        for (packet in listOf(byteArrayOf(3) + frame(65534), pair(0), pair(1), pair(3),
            pair(6), pair(7).also { it[1] = -1 }, byteArrayOf(2))) {
            rx.accept(packet) { result.add(it[2].toInt() and 255) }
        }
        assertEquals(listOf(254,255,0,1,2,3,5,6), result)
    }
}
