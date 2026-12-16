package app.tether.helper

import android.media.AudioDeviceInfo
import android.media.AudioManager
import app.tether.helper.CallForward.State
import app.tether.helper.CallForward.Switch
import java.io.File

/** Only the second Samsung switch. Never touch the first or a pre-existing mode. */
object S8Voice {
    private val marker = File("/data/local/tmp/tether-s8-spectro-v14")
    private val second = Switch.SECOND
    fun stableChecks(previous: Int, routed: Boolean) = if (routed) minOf(3, previous + 1) else 0

    fun needsFallback(event: PathWatch.Event) =
        event == PathWatch.Event.UP_STUCK || event == PathWatch.Event.DOWN_NOTHING

    fun eligible(optIn: Boolean, active: Boolean, ours: Boolean, headphones: Boolean,
                 first: State, second: State): Boolean =
        optIn && active && ours && headphones && first == State.OFF && second == State.OFF

    @Suppress("DEPRECATION")
    fun routed(): Boolean = runCatching {
        val am = ShellEnv.audioManager
        S8Receiver.hasRoute && am.mode == AudioManager.MODE_IN_CALL && !am.isSpeakerphoneOn &&
            am.communicationDevice?.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES
    }.getOrDefault(false)

    fun enable(): Boolean = runCatching {
        if (!eligible(true, true, S8Receiver.hasRoute, routed(), CallAudio.callFwdRead(Switch.FIRST),
                CallAudio.callFwdRead(second))) return false
        marker.writeText("v14")
        CallAudio.callFwdSet(second, true)
        check(CallAudio.callFwdRead(second) == State.ON && CallAudio.callFwdRead(Switch.FIRST) == State.OFF)
        true
    }.getOrElse { stop(); false }

    fun stop() {
        if (!S8Receiver.supported) return
        runCatching {
            if (marker.exists()) {
                CallAudio.callFwdSet(second, false)
                if (CallAudio.callFwdRead(second) == State.OFF) marker.delete()
                else ShellEnv.log("S8 second switch still on; restart phone")
            }
        }.onFailure { ShellEnv.log("S8 second switch restore failed: $it") }
    }
}
