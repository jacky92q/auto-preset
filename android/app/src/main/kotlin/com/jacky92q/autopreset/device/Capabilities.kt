package com.jacky92q.autopreset.device

import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.media.AudioManager
import android.os.Build
import android.os.Vibrator

/** 이 기기에서 실제로 쓸 수 있는 조건과 설정 항목. */
object Capabilities {
    fun isFoldable(context: Context): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_SENSOR_HINGE_ANGLE)

    @Suppress("DEPRECATION")
    fun hasVibrator(context: Context): Boolean = context.getSystemService(Vibrator::class.java).hasVibrator()

    private fun has(context: Context, sensor: Int): Boolean =
        context.getSystemService(SensorManager::class.java).getDefaultSensor(sensor) != null

    /** 음량 단계 수와 밝기 최댓값. 키는 액션 이름입니다. */
    fun maxima(context: Context): Map<String, Int> {
        val audio = context.getSystemService(AudioManager::class.java)
        return mapOf(
            "brightness" to SettingsApplier.maxBrightness(),
            "mediaVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
            "ringVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_RING),
            "notificationVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_NOTIFICATION),
            "alarmVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_ALARM),
        )
    }

    fun conditions(context: Context): List<String> = listOfNotNull(
        "light".takeIf { has(context, Sensor.TYPE_LIGHT) },
        "battery",
        "apps",
        "time",
        "fold".takeIf { isFoldable(context) },
        "audio",
        "orientation",
        "network",
        "mediaPlaying",
        "call",
        "powerSave",
        "faceDown".takeIf { has(context, Sensor.TYPE_ACCELEROMETER) },
    )

    fun actions(context: Context): List<String> = listOfNotNull(
        "brightness",
        "timeoutSec",
        "blueFilter",
        "extraDim",
        "ringerMode",
        "dnd",
        "mediaVolume",
        "ringVolume",
        "notificationVolume",
        "alarmVolume",
        "touchSound",
        "haptics".takeIf { hasVibrator(context) },
        "autoRotate".takeIf { has(context, Sensor.TYPE_ACCELEROMETER) },
        "fontScale",
    )
}
