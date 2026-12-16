package app.tether.helper

import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import java.io.File

/** Only the shell helper changes the route, under the call lock. */
object S8Receiver {
    val supported get() = Build.MODEL == "SM-G950F" && Build.VERSION.SDK_INT == 36
    private val marker = File("/data/local/tmp/tether-s8-v12-receiver")
    private var owned = false
    val hasRoute get() = owned
    private var tried = false
    private var since = 0L
    private const val HP = AudioDeviceInfo.TYPE_WIRED_HEADPHONES

    private const val LEASE = "/data/local/tmp/phone-s8-receiver.lease"
    fun refreshLease() {
        runCatching {
            val flags = android.system.OsConstants.O_CREAT or android.system.OsConstants.O_WRONLY or
                android.system.OsConstants.O_NOFOLLOW or android.system.OsConstants.O_EXCL
            File("$LEASE.new").delete()
            android.system.Os.close(android.system.Os.open("$LEASE.new", flags, 384))
            android.system.Os.rename("$LEASE.new", LEASE)
        }
    }
    fun releaseLease() { runCatching { File(LEASE).delete() } }

    enum class Action { CONNECT, KEEP, RELEASE }
    fun decide(ours: Boolean, attempted: Boolean, eligible: Boolean, other: Boolean, phones: Boolean, settled: Boolean): Action =
        when {
            ours && (!eligible || other || (settled && !phones)) -> Action.RELEASE
            !ours && !attempted && eligible && !other && !phones -> Action.CONNECT
            else -> Action.KEEP
        }

    private fun route(on: Boolean) {
        val binder = Class.forName("android.os.ServiceManager").getMethod("getService", String::class.java).invoke(null, "audio")
        val audio = Class.forName("android.media.IAudioService\$Stub").getMethod("asInterface", IBinder::class.java).invoke(null, binder)
        val attr = Class.forName("android.media.AudioDeviceAttributes")
        val hp = attr.getConstructor(Int::class.javaPrimitiveType, Int::class.javaPrimitiveType, String::class.java)
            .newInstance(attr.getField("ROLE_OUTPUT").getInt(null), HP, "")
        Class.forName("android.media.IAudioService").getMethod("setWiredDeviceConnectionState",
            attr, Int::class.javaPrimitiveType, String::class.java)
            .invoke(audio, hp, if (on) 1 else 0, ShellEnv.SHELL_PACKAGE)
    }

    private fun release() {
        if (!owned) return
        runCatching {
            route(false)
            owned = false
            marker.delete()
            ShellEnv.log("S8 virtual headphone released")
        }.onFailure { ShellEnv.log("S8 release failed: $it") }
    }

    private fun boot(): String = File("/proc/sys/kernel/random/boot_id").readText().trim().also {
        require(it.length == 36)
    }
    fun recover() {
        if (!supported) return
        runCatching {
            if (marker.exists()) {
                val id = boot()
                if (marker.readText() == id) { owned = true; release() }
                else marker.delete()
            }
        }
    }

    fun stop() { release(); tried = false }

    @Suppress("DEPRECATION")
    fun update(active: Boolean): String {
        if (!supported) return ""
        return runCatching {
            val am = ShellEnv.audioManager
            val types = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
            val other = CallForward.isHeadset(types.filter { it != HP })
            val eligible = active && am.mode == AudioManager.MODE_IN_CALL && !am.isSpeakerphoneOn
            val settled = SystemClock.elapsedRealtime() - since > 1500
            if (!owned && (other || HP in types || am.isSpeakerphoneOn)) tried = true
            when (decide(owned, tried, eligible, other, HP in types, settled)) {
                Action.CONNECT -> {
                    tried = true
                    val id = boot()
                    marker.writeText(id)
                    owned = true
                    since = SystemClock.elapsedRealtime()
                    route(true)
                    ShellEnv.log("S8 virtual headphone requested")
                }
                Action.RELEASE -> release()
                Action.KEEP -> Unit
            }
            if (owned) ", S8 virtual headphone requested" else ", S8 normal route"
        }.getOrElse {
            release()
            ShellEnv.log("S8 virtual headphone unavailable: $it")
            ", S8 route unavailable"
        }
    }
}
