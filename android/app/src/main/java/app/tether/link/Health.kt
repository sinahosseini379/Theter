package app.tether.link

import android.content.Context
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** One process session per transport. Never count application startup as recovery. */
internal class HealthTimer {
    var since: Long? = null
    var lost: Long? = null
    fun update(up: Boolean, now: Long): Long? {
        if (up == (since != null)) return null
        if (!up) { since = null; lost = now; return -1L }
        since = now
        val duration = lost?.let { (now - it).coerceAtLeast(0) }
        lost = null
        return duration
    }
}

internal object Health {
    private val timers = mapOf("ble" to HealthTimer(), "tcp" to HealthTimer(), "direct" to HealthTimer())
    private fun prefs(c: Context) = c.getSharedPreferences("phone_health", Context.MODE_PRIVATE)
    private fun dates(): List<String> {
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val cal = Calendar.getInstance()
        return List(7) { fmt.format(cal.time).also { cal.add(Calendar.DATE,-1) } }.reversed()
    }
    @Synchronized fun set(c: Context, type: String, up: Boolean) {
        val duration = timers.getValue(type).update(up,SystemClock.elapsedRealtime()) ?: return
        val p = prefs(c)
        val days = dates()
        val key = days.last() + type
        val edit = p.edit()
        p.all.keys.filter { it.startsWith("20") && it.take(10) !in days }.forEach { edit.remove(it) }
        if (duration < 0) edit.putInt(key,p.getInt(key,0)+1).putLong(type+"lost",System.currentTimeMillis())
        else edit.putLong(key+"ms",p.getLong(key+"ms",0)+duration)
            .putInt(key+"count",p.getInt(key+"count",0)+1).putLong(type+"last",duration)
        edit.apply()
    }
    @Synchronized fun json(c: Context): JSONObject {
        val p = prefs(c)
        val days = dates()
        return JSONObject().apply {
            put("days", JSONArray(days))
            timers.forEach { (type,timer) ->
                val key = days.last()+type
                put(type,JSONObject().apply {
                    put("up", timer.since != null)
                    timer.since?.let { put("seconds",(SystemClock.elapsedRealtime()-it)/1000) }
                    put("drops",JSONArray(days.map { p.getInt(it+type,0) }))
                    val count = p.getInt(key+"count",0)
                    if (count>0) put("mean",p.getLong(key+"ms",0)/count)
                    if(p.contains(type+"lost")) put("lastLoss",p.getLong(type+"lost",0))
                    if(p.contains(type+"last")) put("last",p.getLong(type+"last",0))
                })
            }
        }
    }
}
