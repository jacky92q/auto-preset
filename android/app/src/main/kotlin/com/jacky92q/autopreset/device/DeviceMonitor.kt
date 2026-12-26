package com.jacky92q.autopreset.device

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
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

        /** 지켜봐야 하는 조건 키. null 이면 전부(화면에 상태를 보여줄 때). */
        fun needs(): Set<String>? = null
    }

    private val handler = Handler(Looper.getMainLooper())
    private val sensors = context.getSystemService(SensorManager::class.java)
    private val usage = context.getSystemService(UsageStatsManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val listeners = LinkedHashSet<Listener>()

    private val audio = context.getSystemService(AudioManager::class.java)
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val foldable = Capabilities.isFoldable(context)

    val hasLightSensor = sensors.getDefaultSensor(Sensor.TYPE_LIGHT) != null

    private var hingeAngle: Float? = null
    private var faceDown = false

    private var lux: Float? = null
    private var battery: Int? = null
    private var charging = false
    private var lastApp: String? = null
    private var lastQuery = 0L
    private var lastLuxDispatch = 0L

    private var needed: Set<String>? = null
    private var lightOn = false
    private var motionOn = false
    private var hingeOn = false

    private val tick = object : Runnable {
        override fun run() {
            dispatch()
            handler.postDelayed(this, interval())
        }
    }

    /** 화면이 꺼지면 느리게, 앱 감지가 필요 없으면 덜 자주 확인합니다. */
    private fun interval(): Long = when {
        !power.isInteractive -> 5_000L
        needs("apps") -> 1_000L
        else -> 2_000L
    }

    private fun needs(key: String): Boolean = needed?.contains(key) ?: true

    /** 쓰는 조건이 있고 화면이 켜져 있을 때만 센서를 켭니다. 힌지는 접을 때 화면이 꺼지므로 예외입니다. */
    private fun updateSensors() {
        if (listeners.isEmpty()) return
        val sets = listeners.map { it.needs() }
        needed = if (sets.any { it == null }) null else sets.filterNotNull().flatten().toSet()
        val screen = power.isInteractive
        lightOn = toggle(Sensor.TYPE_LIGHT, lightOn, needs("light") && screen)
        motionOn = toggle(Sensor.TYPE_ACCELEROMETER, motionOn, needs("faceDown") && screen)
        if (foldable && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            hingeOn = toggle(Sensor.TYPE_HINGE_ANGLE, hingeOn, needs("fold"))
        }
        // 더는 쓰지 않는 값은 버립니다(화면이 꺼진 동안에는 마지막 값을 유지).
        if (!needs("light")) lux = null
        if (!needs("faceDown")) faceDown = false
    }

    private fun toggle(type: Int, on: Boolean, wanted: Boolean): Boolean {
        if (on == wanted) return on
        val sensor = sensors.getDefaultSensor(type) ?: return false
        if (wanted) return sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL)
        sensors.unregisterListener(this, sensor)
        return false
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_BATTERY_CHANGED -> readBattery(intent)
                // 주기를 화면 상태에 맞게 바로 바꿉니다.
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    handler.removeCallbacks(tick)
                    handler.post(tick)
                }
            }
            dispatch()
        }
    }

    fun acquire(listener: Listener) {
        if (!listeners.add(listener)) return
        if (listeners.size == 1) start()
        updateSensors()
        listener.onSnapshot(snapshot())
    }

    fun release(listener: Listener) {
        if (!listeners.remove(listener)) return
        if (listeners.isEmpty()) stop() else updateSensors()
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag") // 시스템 보호 브로드캐스트만 수신합니다.
    private fun start() {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_CONFIGURATION_CHANGED)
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
        lightOn = false
        motionOn = false
        hingeOn = false
        runCatching { context.unregisterReceiver(receiver) }
        lux = null
        hingeAngle = null
        faceDown = false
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
            states = states(),
        )
    }

    private fun dispatch() {
        if (listeners.isEmpty()) return
        updateSensors()
        val s = snapshot()
        listeners.toList().forEach { it.onSnapshot(s) }
    }

    override fun onSensorChanged(event: SensorEvent) {
        when (event.sensor.type) {
            Sensor.TYPE_LIGHT -> {
                val first = lux == null
                lux = event.values[0]
                val now = SystemClock.elapsedRealtime()
                if (first || now - lastLuxDispatch >= 300) {
                    lastLuxDispatch = now
                    dispatch()
                }
            }
            // 가속도·힌지는 값만 저장하고 다음 주기에 반영합니다.
            Sensor.TYPE_ACCELEROMETER -> faceDown = event.values[2] < -8.5f
            else -> {
                val before = foldState()
                hingeAngle = event.values[0]
                if (before != foldState()) dispatch()
            }
        }
    }

    private fun foldState(): String? = hingeAngle?.let {
        when {
            it < 25f -> "folded"
            it < 160f -> "half"
            else -> "open"
        }
    }

    private fun states(): Map<String, String> {
        val result = LinkedHashMap<String, String>()
        foldState()?.let { result["fold"] = it }
        result["audio"] = audioOutput()
        result["orientation"] =
            if (context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) "landscape" else "portrait"
        result["network"] = network()
        result["mediaPlaying"] = onOff(audio.isMusicActive)
        result["call"] = onOff(audio.mode == AudioManager.MODE_IN_CALL || audio.mode == AudioManager.MODE_IN_COMMUNICATION)
        result["powerSave"] = onOff(power.isPowerSaveMode)
        result["faceDown"] = onOff(faceDown)
        return result
    }

    private fun onOff(value: Boolean) = if (value) "on" else "off"

    @SuppressLint("InlinedApi")
    private fun audioOutput(): String {
        val types = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { it.type }.toSet()
        return when {
            types.any {
                it == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP || it == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    it == AudioDeviceInfo.TYPE_BLE_SPEAKER
            } -> "bluetooth"
            types.any {
                it == AudioDeviceInfo.TYPE_WIRED_HEADSET || it == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                    it == AudioDeviceInfo.TYPE_USB_HEADSET
            } -> "wired"
            else -> "speaker"
        }
    }

    private fun network(): String {
        val caps = runCatching { connectivity.getNetworkCapabilities(connectivity.activeNetwork) }.getOrNull()
        return when {
            caps == null -> "none"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            else -> "other"
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    companion object {
        @SuppressLint("StaticFieldLeak") // applicationContext 만 보관합니다.
        private var instance: DeviceMonitor? = null

        fun get(context: Context): DeviceMonitor =
            instance ?: DeviceMonitor(context.applicationContext).also { instance = it }
    }
}
