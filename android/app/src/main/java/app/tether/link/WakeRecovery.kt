package app.tether.link

/** Preserve direct probes across radio cycles. On a timeout, first look for a fresh advertisement. */
internal class WakeRecovery<T : Any> {
    var peer: T? = null
        private set

    fun stop(radioOff: Boolean) {
        // A temporary adapter shutdown invalidates GATT, not the last verified address.
        if (!radioOff) peer = null
        reset()
    }

    fun verified(device: T) {
        peer = device
        reset()
    }

    private var fastScan = false
    val fastDiscovery get() = fastScan
    fun lost(status: Int) {
        if (peer != null && (status == 8 || status == 147)) {
            attempts = 0
            fastScan = true
            round = 0
        }
    }

    private var attempts = 2
    private var round = 0
    private val windows = longArrayOf(10_000, 30_000, 60_000, 120_000)
    val scanMillis get() = if (fastScan) 2_000L else windows[round]

    fun takeDirectAttempt(): Boolean {
        if (attempts == 0) return false
        attempts--
        return true
    }

    fun scanExpired() {
        attempts = 1
        if (fastScan) { fastScan = false; return }
        round = (round + 1).coerceAtMost(windows.lastIndex)
    }

    private fun reset() {
        fastScan = false
        attempts = 2
        round = 0
    }
}
