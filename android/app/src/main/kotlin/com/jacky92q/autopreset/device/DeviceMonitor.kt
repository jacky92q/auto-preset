package com.jacky92q.autopreset.device

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import com.jacky92q.autopreset.engine.Snapshot
import java.util.Calendar

/** 센서·배터리·포그라운드 앱을 한곳에서 감시합니다. 구독자가 있을 때만 동작합니다(메인 스레드 전용). */
class DeviceMonitor private constructor(private val context: Context) : SensorEventListener {
    fun interface Listener {
        fun onSnapshot(snapshot: Snapshot)
    }

    private val handler = Handler(Looper.getMainLooper())
    private val sensors = context.getSystemService(SensorManager::class.java)
    private val usage = context.getSystemService(UsageStatsManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val listeners = LinkedHashSet<Listener>()

    val hasLightSensor = sensors.getDefaultSensor(Sensor.TYPE_LIGHT) != null

    private var lux: Float? = null
    private var battery: Int? = null
    private var charging = false
    private var lastApp: String? = null
    private var lastQuery = 0L
    private var lastLuxDispatch = 0L

    private val tick = object : Runnable {
        override fun run() {
            dispatch()
            handler.postDelayed(this, TICK_MS)
        }
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_BATTERY_CHANGED) readBattery(intent)
            dispatch()
        }
    }

    fun acquire(listener: Listener) {
        if (!listeners.add(listener)) return
        if (listeners.size == 1) start()
        listener.onSnapshot(snapshot())
    }

    fun release(listener: Listener) {
        if (listeners.remove(listener) && listeners.isEmpty()) stop()
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag") // 시스템 보호 브로드캐스트만 수신합니다.
    private fun start() {
        sensors.getDefaultSensor(Sensor.TYPE_LIGHT)?.let {
            sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_BATTERY_CHANGED)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        context.registerReceiver(receiver, filter)?.let { readBattery(it) }
        handler.post(tick)
    }

    private fun stop() {
        handler.removeCallbacks(tick)
        sensors.unregisterListener(this)
        runCatching { context.unregisterReceiver(receiver) }
        lux = null
    }

    private fun readBattery(intent: Intent) {
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        if (level >= 0 && scale > 0) battery = level * 100 / scale
        charging = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
    }

    /** 사용 정보 접근 권한이 없으면 이벤트가 비어 있어 null 이 유지됩니다. */
    private fun foregroundApp(): String? {
        // 잠금 화면 뒤의 앱은 보이지 않으므로, 잠금을 푼 뒤에 적용(과 알림)되게 합니다.
        if (!power.isInteractive || keyguard.isKeyguardLocked) return null
        val now = System.currentTimeMillis()
        val from = if (lastApp == null) now - 12 * 60 * 60 * 1000L else lastQuery - 5_000L
        runCatching {
            val events = usage.queryEvents(from, now)
            val event = UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                @Suppress("DEPRECATION")
                if (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) lastApp = event.packageName
            }
        }
        lastQuery = now
        return lastApp
    }

    fun snapshot(): Snapshot {
        val c = Calendar.getInstance()
        return Snapshot(
            lux = lux,
            battery = battery,
            charging = charging,
            foregroundApp = foregroundApp(),
            minuteOfDay = c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE),
            dayOfWeek = (c.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1,
        )
    }

    private fun dispatch() {
        if (listeners.isEmpty()) return
        val s = snapshot()
        listeners.toList().forEach { it.onSnapshot(s) }
    }

    override fun onSensorChanged(event: SensorEvent) {
        val first = lux == null
        lux = event.values[0]
        val now = SystemClock.elapsedRealtime()
        if (first || now - lastLuxDispatch >= 300) {
            lastLuxDispatch = now
            dispatch()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    companion object {
        private const val TICK_MS = 1_000L

        @SuppressLint("StaticFieldLeak") // applicationContext 만 보관합니다.
        private var instance: DeviceMonitor? = null

        fun get(context: Context): DeviceMonitor =
            instance ?: DeviceMonitor(context.applicationContext).also { instance = it }
    }
}
