package com.jacky92q.autopreset.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import com.jacky92q.autopreset.MainActivity
import com.jacky92q.autopreset.R
import com.jacky92q.autopreset.device.DeviceMonitor

class AutomationService : Service() {
    private lateinit var controller: AutomationController
    private var shownName: String? = null

    private val listener = DeviceMonitor.Listener { snapshot ->
        controller.evaluate(snapshot)
        val name = controller.presetName(controller.activeId)
        if (name != shownName) {
            shownName = name
            getSystemService(NotificationManager::class.java).notify(ID, notification(name))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        controller = AutomationController.get(this)
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "자동화 실행 상태", NotificationManager.IMPORTANCE_LOW),
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification(shownName)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
        if (!controller.enabled) {
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        DeviceMonitor.get(this).acquire(listener)
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        DeviceMonitor.get(this).release(listener)
        super.onDestroy()
    }

    private fun notification(presetName: String?): Notification =
        Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle("AutoPreset 실행 중")
            .setContentText(presetName?.let { "적용 중: $it" } ?: "조건을 기다리는 중")
            .setOngoing(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .build()

    companion object {
        private const val CHANNEL = "automation"
        private const val ID = 1

        var running = false
            private set

        /** 시스템이 백그라운드 시작을 거부하면 false. */
        fun start(context: Context): Boolean = runCatching {
            context.startForegroundService(Intent(context, AutomationService::class.java))
        }.onFailure { Log.w("AutoPreset", "service start failed", it) }.isSuccess

        fun stop(context: Context) {
            context.stopService(Intent(context, AutomationService::class.java))
        }
    }
}
