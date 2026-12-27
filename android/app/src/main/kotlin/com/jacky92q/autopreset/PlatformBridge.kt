package com.jacky92q.autopreset

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AppOpsManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import com.jacky92q.autopreset.device.Capabilities
import com.jacky92q.autopreset.device.DeviceMonitor
import com.jacky92q.autopreset.device.PresetToast
import com.jacky92q.autopreset.engine.Snapshot
import com.jacky92q.autopreset.service.AutomationController
import com.jacky92q.autopreset.service.AutomationService
import com.jacky92q.autopreset.service.CaptureSession
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Dart 와의 MethodChannel / EventChannel 연결. */
class PlatformBridge(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "autopreset/methods")
    private val events = EventChannel(messenger, "autopreset/status")
    private val monitor = DeviceMonitor.get(activity)
    private val controller = AutomationController.get(activity)
    private val session = CaptureSession(activity)
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var visible = true
    private val listener = DeviceMonitor.Listener { emit(it) }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
        // 앱을 열었을 때 서비스가 죽어 있으면 되살립니다.
        if (controller.enabled || session.active) AutomationService.start(activity)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "syncPresets" -> {
                controller.sync(call.arguments as String)
                val snapshot = monitor.snapshot()
                // 센서 값이 아직 없을 때 바로 판정하면 적용 중인 프리셋이 잠깐 풀리므로 유예를 둡니다.
                val ready = snapshot.battery != null && (snapshot.lux != null || !monitor.hasLightSensor)
                controller.evaluate(snapshot, immediate = ready)
                result.success(null)
            }
            "setAutomationEnabled" -> setEnabled(call.arguments as Boolean, result)
            "startCapture" -> startCapture(call.arguments as String, result)
            "finishCapture" -> {
                finishCapture(call.arguments as Boolean)
                result.success(null)
            }
            "takeCaptureResult" -> result.success(takeResult())
            "takeLearned" -> result.success(controller.takeLearned())
            "getCapabilities" -> result.success(
                mapOf(
                    "conditions" to Capabilities.conditions(activity),
                    "actions" to Capabilities.actions(activity),
                    "maxima" to Capabilities.maxima(activity),
                ),
            )
            "testToast" -> {
                PresetToast(activity.applicationContext).show("토스트가 이렇게 표시돼요", true)
                result.success(null)
            }
            "getPermissions" -> result.success(permissions())
            "openPermission" -> {
                openPermission(call.arguments as String)
                result.success(null)
            }
            "getInstalledApps" -> thread {
                val apps = installedApps()
                main.post { result.success(apps) }
            }
            else -> result.notImplemented()
        }
    }

    private fun setEnabled(value: Boolean, result: MethodChannel.Result) {
        controller.enabled = value
        if (value) {
            if (!AutomationService.start(activity)) {
                controller.enabled = false
                return result.error("service", "백그라운드 서비스를 시작하지 못했습니다.", null)
            }
        } else {
            AutomationService.stop(activity)
        }
        emit(monitor.snapshot())
        result.success(null)
    }

    private fun startCapture(draft: String, result: MethodChannel.Result) {
        val notifications = activity.getSystemService(NotificationManager::class.java)
        if (!Settings.System.canWrite(activity)) {
            return result.error("permission", "'시스템 설정 변경' 권한이 필요합니다.", null)
        }
        if (!Settings.canDrawOverlays(activity) && !notifications.areNotificationsEnabled()) {
            return result.error("permission", "저장 버튼을 보여주려면 '다른 앱 위에 표시' 또는 알림 권한이 필요합니다.", null)
        }
        controller.beginCapture(draft)
        if (!AutomationService.start(activity)) {
            session.cancel()
            return result.error("service", "백그라운드 서비스를 시작하지 못했습니다.", null)
        }
        result.success(null)
        // 직전에 보던 화면으로 돌아갑니다.
        activity.moveTaskToBack(true)
    }

    fun finishCapture(save: Boolean) {
        if (save) session.save(monitor.snapshot()) else session.cancel()
        if (controller.enabled) AutomationService.start(activity) else AutomationService.stop(activity)
        emit(monitor.snapshot())
    }

    private fun takeResult(): String? = session.takeResult()?.let { json ->
        json.optString("app").takeIf { it.isNotEmpty() }?.let { json.put("appLabel", label(it)) }
        json.toString()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        if (visible) monitor.acquire(listener)
    }

    override fun onCancel(arguments: Any?) {
        monitor.release(listener)
        sink = null
    }

    fun setVisible(value: Boolean) {
        visible = value
        if (sink == null) return
        if (value) monitor.acquire(listener) else monitor.release(listener)
    }

    fun dispose() {
        onCancel(null)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    private fun emit(s: Snapshot) {
        sink?.success(
            mapOf(
                "lux" to s.lux?.toDouble(),
                "hasLightSensor" to monitor.hasLightSensor,
                "battery" to s.battery,
                "charging" to s.charging,
                "foregroundApp" to s.foregroundApp,
                "foregroundLabel" to s.foregroundApp?.let { label(it) },
                "automationEnabled" to controller.enabled,
                "serviceRunning" to AutomationService.running,
                "activePresetId" to if (controller.enabled) controller.activeId else null,
                "failedActions" to controller.failedKeys,
                "capturing" to session.active,
                "captureReady" to session.hasResult,
                "learnedReady" to controller.hasLearned,
                "states" to s.states,
            ),
        )
    }

    private fun label(packageName: String): String = runCatching {
        val pm = activity.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(packageName, 0)).toString()
    }.getOrDefault(packageName)

    private fun installedApps(): List<Map<String, String>> {
        val pm = activity.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .map { mapOf("package" to it.activityInfo.packageName, "label" to it.loadLabel(pm).toString()) }
            .distinctBy { it["package"] }
            .sortedBy { it["label"]!!.lowercase() }
    }

    private fun usageGranted(): Boolean {
        val ops = activity.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), activity.packageName)
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun permissions(): Map<String, Boolean> = mapOf(
        "writeSettings" to Settings.System.canWrite(activity),
        "overlay" to Settings.canDrawOverlays(activity),
        "usageAccess" to usageGranted(),
        "dndAccess" to activity.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted,
        "notifications" to activity.getSystemService(NotificationManager::class.java).areNotificationsEnabled(),
        "batteryOptimization" to activity.getSystemService(PowerManager::class.java)
            .isIgnoringBatteryOptimizations(activity.packageName),
    )

    @SuppressLint("BatteryLife")
    private fun openPermission(id: String) {
        val own = Uri.parse("package:${activity.packageName}")
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, own)
        if (id == "notifications" && Build.VERSION.SDK_INT >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) {
            val prefs = activity.getSharedPreferences("ui", Context.MODE_PRIVATE)
            if (!prefs.getBoolean("askedNotifications", false)) {
                prefs.edit().putBoolean("askedNotifications", true).apply()
                activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                return
            }
        }
        val intent = when (id) {
            "writeSettings" -> Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, own)
            "overlay" -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, own)
            "usageAccess" -> Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
            "dndAccess" -> Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
            "batteryOptimization" -> Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, own)
            else -> details
        }
        // 제조사에 따라 없는 설정 화면이 있어 앱 정보 화면으로 대체합니다.
        runCatching { activity.startActivity(intent) }.onFailure { runCatching { activity.startActivity(details) } }
    }
}
