package com.jacky92q.autopreset.service

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import com.jacky92q.autopreset.device.ActionExecutor
import com.jacky92q.autopreset.device.Capabilities
import com.jacky92q.autopreset.device.SettingsApplier
import com.jacky92q.autopreset.engine.ActionGroups
import com.jacky92q.autopreset.engine.CaptureDiff
import com.jacky92q.autopreset.engine.Snapshot
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * "실제 환경에서 맞추기" 세션. 시작 전 설정을 저장해 두었다가 끝나면 되돌립니다.
 * 상태는 모두 디스크에 있어 프로세스가 재시작돼도 이어집니다(메인 스레드 전용).
 */
class CaptureSession(private val context: Context, private val executor: ActionExecutor = SettingsApplier(context)) {
    private val prefs = context.getSharedPreferences("capture", Context.MODE_PRIVATE)
    private val audio = context.getSystemService(AudioManager::class.java)

    val active: Boolean get() = prefs.contains("original")

    val hasResult: Boolean get() = prefs.contains("result")

    val expired: Boolean get() = active && System.currentTimeMillis() - prefs.getLong("startedAt", 0) > TIMEOUT_MS

    /** [draft] 는 Dart 가 돌려받을 편집 중인 프리셋 JSON 입니다. */
    fun begin(draft: String) {
        if (active) return
        val original = JSONObject()
        KEYS.forEach { key -> executor.capture(key)?.let { original.put(key, it) } }
        // 기존 프리셋을 고치는 경우, 그 값을 먼저 적용한 상태에서 조정합니다.
        val actions = JSONObject(draft).getJSONObject("preset").optJSONObject("actions") ?: JSONObject()
        ActionGroups.from(actions).forEach { (key, value) -> executor.apply(key, value) }
        prefs.edit()
            .clear()
            .putString("original", original.toString())
            .putString("start", current().toString())
            .putString("draft", draft)
            .putLong("startedAt", System.currentTimeMillis())
            .apply()
    }

    /** 조정하던 앱을 기억합니다. 홈 화면·설정 앱 등은 제외합니다. */
    fun observe(snapshot: Snapshot) {
        if (!active) return
        val edit = prefs.edit()
        snapshot.foregroundApp?.takeIf { it !in ignoredApps() }?.let { edit.putString("app", it) }
        snapshot.lux?.let { edit.putFloat("lux", it) }
        edit.apply()
    }

    fun save(snapshot: Snapshot) {
        if (!active) return
        observe(snapshot)
        val start = JSONObject(prefs.getString("start", "{}")!!)
        val end = current()
        val result = JSONObject(prefs.getString("draft", "{}")!!)
            .put("values", end)
            .put("changed", JSONArray(CaptureDiff.changed(start.toStrings(), end.toStrings())))
        prefs.getString("app", null)?.let { result.put("app", it) }
        snapshot.states["fold"]?.let { result.put("fold", it) }
        if (prefs.contains("lux")) result.put("lux", prefs.getFloat("lux", 0f).toDouble())
        restore()
        prefs.edit().clear().putString("result", result.toString()).apply()
    }

    fun cancel() {
        if (!active) return
        restore()
        prefs.edit().clear().apply()
    }

    fun takeResult(): JSONObject? = prefs.getString("result", null)?.let {
        prefs.edit().remove("result").apply()
        JSONObject(it)
    }

    private fun restore() {
        val original = JSONObject(prefs.getString("original", "{}")!!)
        original.keys().forEach { executor.apply(it, original.getJSONObject(it)) }
    }

    /** 현재 기기 설정을 프리셋 액션 형식으로 읽습니다. */
    private fun current(): JSONObject {
        val result = JSONObject()
        executor.capture("brightness")?.let {
            val level = (it.getInt("raw") * 100.0 / SettingsApplier.maxBrightness()).roundToInt().coerceIn(0, 100)
            result.put("brightness", JSONObject().put("auto", it.getBoolean("auto")).put("level", level))
        }
        executor.capture("timeout")?.let { result.put("timeoutSec", it.getInt("seconds")) }
        executor.capture(ActionGroups.SOUND)?.let {
            val mode = it.getString("mode")
            result.put("ringerMode", mode)
            if (mode == "normal") {
                result.put("ringVolume", percent(AudioManager.STREAM_RING, it.getInt("ringRaw")))
                result.put("notificationVolume", percent(AudioManager.STREAM_NOTIFICATION, it.getInt("notificationRaw")))
            }
        }
        executor.capture("media")?.let { result.put("mediaVolume", percent(AudioManager.STREAM_MUSIC, it.getInt("raw"))) }
        listOf("autoRotate", "touchSound", "haptics").forEach { key ->
            executor.capture(key)?.let { result.put(key, it.getBoolean("on")) }
        }
        executor.capture("fontScale")?.let { result.put("fontScale", it.getInt("percent")) }
        executor.capture("alarm")?.let { result.put("alarmVolume", percent(AudioManager.STREAM_ALARM, it.getInt("raw"))) }
        executor.capture("dnd")?.let {
            result.put("dnd", it.getInt("filter") > NotificationManager.INTERRUPTION_FILTER_ALL)
        }
        if (!Capabilities.hasVibrator(context)) result.remove("haptics")
        return result
    }

    private fun percent(stream: Int, raw: Int): Int = (raw * 100.0 / audio.getStreamMaxVolume(stream)).roundToInt()

    private fun JSONObject.toStrings(): Map<String, String> = keys().asSequence().associateWith { get(it).toString() }

    private fun ignoredApps(): Set<String> {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val launchers = context.packageManager.queryIntentActivities(home, 0).map { it.activityInfo.packageName }
        return launchers.toSet() + setOf(context.packageName, "com.android.systemui", "com.android.settings")
    }

    private companion object {
        val KEYS = listOf(
            "brightness", "timeout", ActionGroups.SOUND, "media", "alarm", "autoRotate",
            "touchSound", "haptics", "fontScale", "dnd", "filter", "dim",
        )
        const val TIMEOUT_MS = 30 * 60 * 1000L
    }
}
