package app.tether.link

/** Main-thread outbox. A wake requests the current snapshot, so queued wakes coalesce.
 * The transport nonce changes on each attempt and is never reused as encryption input.
 */
internal class WakeDelivery {
    var pending = false
        private set
    private var queued = false
    private var token: ByteArray? = null
    private var confirmed = false
    private var written = false
    val inFlight get() = token != null

    fun enqueue() {
        pending = true
        if (inFlight) queued = true
    }

    fun begin(nonce: ByteArray, needsReceipt: Boolean) {
        check(pending && !inFlight)
        token = nonce.copyOf()
        confirmed = !needsReceipt
        written = false
    }

    fun confirm(value: ByteArray): Boolean {
        if (!value.contentEquals(token)) return false
        confirmed = true
        settle()
        return true
    }

    fun written() {
        written = true
        settle()
    }

    private fun settle() {
        if (inFlight && confirmed && written) {
            token = null
            pending = queued
            queued = false
        }
    }

    fun disconnected() {
        token = null
        queued = false
        // A fresh authenticated session will send the newest snapshot.
    }

    fun clear() { disconnected(); pending = false }
}
