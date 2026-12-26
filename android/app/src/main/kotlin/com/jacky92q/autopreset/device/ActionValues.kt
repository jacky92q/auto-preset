package com.jacky92q.autopreset.device

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import com.jacky92q.autopreset.engine.ActionGroups
import org.json.JSONObject
import kotlin.math.roundToInt

/** 현재 기기 설정을 프리셋 액션 형식으로 읽습니다. 화면 필터는 앱이 그리는 것이라 제외합니다. */
class ActionValues(private val context: Context, private val executor: ActionExecutor) {
    private val audio = context.getSystemService(AudioManager::class.java)

    fun read(): JSONObject {
        val result = JSONObject()
        executor.capture("brightness")?.let {
            val level = (it.getInt("raw") * 100.0 / SettingsApplier.maxBrightness()).roundToInt().coerceIn(0, 100)
            result.put("brightness", JSONObject().put("auto", it.getBoolean("auto")).put("level", level))
        }
        executor.capture("timeout")?.let { result.put("timeoutSec", it.getInt("seconds")) }
        executor.capture(ActionGroups.SOUND)?.let {
            val mode = it.getString("mode")
            result.put("ringerMode", mode)
            // 무음·진동에서는 벨 음량이 0 이 되므로 읽지 않습니다.
            if (mode == "normal") {
                result.put("ringVolume", percent(AudioManager.STREAM_RING, it.getInt("ringRaw")))
                result.put("notificationVolume", percent(AudioManager.STREAM_NOTIFICATION, it.getInt("notificationRaw")))
            }
        }
        executor.capture("media")?.let { result.put("mediaVolume", percent(AudioManager.STREAM_MUSIC, it.getInt("raw"))) }
        executor.capture("alarm")?.let { result.put("alarmVolume", percent(AudioManager.STREAM_ALARM, it.getInt("raw"))) }
        listOf("autoRotate", "touchSound", "haptics").forEach { key ->
            if (key != "haptics" || Capabilities.hasVibrator(context)) {
                executor.capture(key)?.let { result.put(key, it.getBoolean("on")) }
            }
        }
        executor.capture("fontScale")?.let { result.put("fontScale", it.getInt("percent")) }
        executor.capture("dnd")?.let {
            result.put("dnd", it.getInt("filter") > NotificationManager.INTERRUPTION_FILTER_ALL)
        }
        return result
    }

    private fun percent(stream: Int, raw: Int): Int = (raw * 100.0 / audio.getStreamMaxVolume(stream)).roundToInt()
}
