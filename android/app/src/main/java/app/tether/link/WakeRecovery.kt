package app.tether.link

/** Start with two direct attempts. After that, alternate discovery with one probe. */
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

    private var attempts = 2
    private var round = 0
    private val windows = longArrayOf(10_000, 30_000, 60_000, 120_000)
    val scanMillis get() = windows[round]

    fun takeDirectAttempt(): Boolean {
        if (attempts == 0) return false
        attempts--
        return true
    }

    fun scanExpired() {
        attempts = 1
        round = (round + 1).coerceAtMost(windows.lastIndex)
    }

    private fun reset() {
        attempts = 2
        round = 0
    }
}
