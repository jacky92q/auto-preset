package com.jacky92q.autopreset.device

import android.Manifest
import android.app.NotificationManager
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.content.res.Resources
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import android.util.Log
import com.jacky92q.autopreset.engine.ActionGroups
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * 설정 그룹의 현재 값 읽기/쓰기. Shizuku 등 상위 권한 구현을 추가하려면
 * 이 인터페이스를 구현해 AutomationController 에 주입하면 됩니다.
 */
interface ActionExecutor {
    /** 복원에 쓸 현재 값. 읽을 수 없으면 null. */
    fun capture(key: String): JSONObject?

    /** 성공하면 true. 권한이 없으면 false 이며 예외를 던지지 않습니다. */
    fun apply(key: String, value: JSONObject): Boolean
}

class SettingsApplier(private val context: Context) : ActionExecutor {
    private val resolver get() = context.contentResolver
    private val audio = context.getSystemService(AudioManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val uiMode = context.getSystemService(UiModeManager::class.java)

    override fun capture(key: String): JSONObject? = runCatching {
        when (key) {
            "brightness" -> JSONObject()
                .put("auto", system(Settings.System.SCREEN_BRIGHTNESS_MODE) == Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC)
                .put("raw", system(Settings.System.SCREEN_BRIGHTNESS))
            "timeout" -> JSONObject().put("seconds", system(Settings.System.SCREEN_OFF_TIMEOUT) / 1000)
            "darkMode" -> JSONObject().put("on", isDark())
            ActionGroups.SOUND -> JSONObject()
                .put("mode", modeName(audio.ringerMode))
                .put("ringRaw", audio.getStreamVolume(AudioManager.STREAM_RING))
                .put("notificationRaw", audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION))
            "media" -> JSONObject().put("raw", audio.getStreamVolume(AudioManager.STREAM_MUSIC))
            "autoRotate" -> JSONObject().put("on", system(Settings.System.ACCELEROMETER_ROTATION) == 1)
            else -> null
        }
    }.getOrNull()

    override fun apply(key: String, value: JSONObject): Boolean = runCatching {
        when (key) {
            "brightness" -> brightness(value)
            "timeout" -> write(Settings.System.SCREEN_OFF_TIMEOUT, value.getInt("seconds") * 1000)
            "darkMode" -> darkMode(value.getBoolean("on"))
            ActionGroups.SOUND -> sound(value)
            "media" -> {
                volume(AudioManager.STREAM_MUSIC, value, "percent", "raw")
                true
            }
            "autoRotate" -> write(Settings.System.ACCELEROMETER_ROTATION, if (value.getBoolean("on")) 1 else 0)
            else -> false
        }
    }.onFailure { Log.w("AutoPreset", "apply $key failed", it) }.getOrDefault(false)

    private fun system(name: String): Int = Settings.System.getInt(resolver, name)

    private fun write(name: String, v: Int): Boolean =
        Settings.System.canWrite(context) && Settings.System.putInt(resolver, name, v)

    private fun brightness(v: JSONObject): Boolean {
        val auto = v.optBoolean("auto")
        val modeOk = write(
            Settings.System.SCREEN_BRIGHTNESS_MODE,
            if (auto) Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC else Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL,
        )
        if (!modeOk) return false
        val raw = when {
            v.has("raw") -> v.getInt("raw")
            auto -> return true
            else -> (maxBrightness() * v.getInt("level") / 100.0).roundToInt().coerceAtLeast(1)
        }
        return write(Settings.System.SCREEN_BRIGHTNESS, raw)
    }

    /** 밝기 최댓값은 제조사마다 다를 수 있습니다. */
    private fun maxBrightness(): Int {
        val system = Resources.getSystem()
        val id = system.getIdentifier("config_screenBrightnessSettingMaximum", "integer", "android")
        return if (id != 0) system.getInteger(id) else 255
    }

    private fun sound(v: JSONObject): Boolean {
        if (v.has("mode")) {
            val target = when (v.getString("mode")) {
                "silent" -> AudioManager.RINGER_MODE_SILENT
                "vibrate" -> AudioManager.RINGER_MODE_VIBRATE
                else -> AudioManager.RINGER_MODE_NORMAL
            }
            val needsPolicy = target == AudioManager.RINGER_MODE_SILENT ||
                audio.ringerMode == AudioManager.RINGER_MODE_SILENT
            if (needsPolicy && !notifications.isNotificationPolicyAccessGranted) return false
            audio.ringerMode = target
        }
        // 무음/진동 상태에서 벨 음량을 바꾸면 모드가 풀리므로 건너뜁니다.
        if (audio.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            volume(AudioManager.STREAM_RING, v, "ring", "ringRaw")
            volume(AudioManager.STREAM_NOTIFICATION, v, "notification", "notificationRaw")
        }
        return true
    }

    private fun volume(stream: Int, v: JSONObject, percentKey: String, rawKey: String) {
        val index = when {
            v.has(rawKey) -> v.getInt(rawKey)
            v.has(percentKey) -> (audio.getStreamMaxVolume(stream) * v.getInt(percentKey) / 100.0).roundToInt()
            else -> return
        }
        audio.setStreamVolume(stream, index, 0)
    }

    private fun isDark(): Boolean =
        context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES

    /**
     * 일반 앱은 시스템 다크 모드를 바꿀 수 없습니다. adb 로 WRITE_SECURE_SETTINGS 를 받은 경우에만
     * 시도하며, 반영 여부는 제조사에 따라 다릅니다(실험적).
     */
    private fun darkMode(on: Boolean): Boolean {
        if (context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) != PackageManager.PERMISSION_GRANTED) {
            return false
        }
        if (isDark() == on) return true
        Settings.Secure.putInt(resolver, "ui_night_mode", if (on) 2 else 1)
        uiMode.nightMode = if (on) UiModeManager.MODE_NIGHT_YES else UiModeManager.MODE_NIGHT_NO
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // car mode 를 켰다 끄면 일부 기기에서 secure 설정이 다시 읽힙니다.
            uiMode.enableCarMode(0)
            uiMode.disableCarMode(0)
        }
        return true
    }

    private fun modeName(mode: Int) = when (mode) {
        AudioManager.RINGER_MODE_SILENT -> "silent"
        AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
        else -> "normal"
    }
}
