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
import com.jacky92q.autopreset.device.CaptureOverlay
import com.jacky92q.autopreset.device.DeviceMonitor
import com.jacky92q.autopreset.device.ScreenFilter
import com.jacky92q.autopreset.engine.Snapshot

class AutomationService : Service() {
    private lateinit var controller: AutomationController
    private var shownName: String? = null
    private var shownCapturing = false
    private lateinit var session: CaptureSession
    private lateinit var overlay: CaptureOverlay

    private val listener = object : DeviceMonitor.Listener {
        override fun onSnapshot(snapshot: Snapshot) {
            if (session.expired) session.cancel()
            session.observe(snapshot)
            controller.evaluate(snapshot)
            refresh()
            if (!controller.enabled && !session.active) stopSelf()
        }

        override fun needs(): Set<String>? = if (session.active) null else controller.neededConditions
    }

    /** 알림과 떠 있는 버튼을 현재 상태에 맞춥니다. */
    private fun refresh() {
        if (session.active) overlay.show() else overlay.hide()
        val name = controller.presetName(controller.activeId)
        if (name != shownName || session.active != shownCapturing) {
            shownName = name
            shownCapturing = session.active
            getSystemService(NotificationManager::class.java).notify(ID, notification())
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        controller = AutomationController.get(this)
        session = CaptureSession(this)
        overlay = CaptureOverlay(
            this,
            onSave = { startActivity(saveIntent(this).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) },
            onCancel = {
                session.cancel()
                start(this)
            },
        )
        createChannel(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_CANCEL -> session.cancel()
            ACTION_PAUSE -> controller.pause()
            ACTION_RESUME -> controller.enabled = true
        }
        if (controller.enabled) getSystemService(NotificationManager::class.java).cancel(PAUSED_ID)
        shownCapturing = session.active
        val notification = notification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
        if (!controller.enabled && !session.active) {
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        ScreenFilter.get(this).sync()
        DeviceMonitor.get(this).acquire(listener)
        refresh()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        overlay.hide()
        // 알림에서 껐을 때는 화면 상태를 그대로 둡니다.
        if (controller.paused) showPaused(this) else ScreenFilter.get(this).hide()
        DeviceMonitor.get(this).release(listener)
        super.onDestroy()
    }

    private fun notification(): Notification {
        val capturing = session.active
        val builder = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(if (capturing) "설정을 맞추는 중" else "AutoPreset 실행 중")
            .setContentText(
                when {
                    capturing -> "원하는 값으로 조정한 뒤 저장을 누르세요"
                    shownName != null -> "적용 중: $shownName"
                    else -> "조건을 기다리는 중"
                },
            )
            .setOngoing(true)
            .setContentIntent(
                PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE),
            )
        if (capturing) {
            val save = PendingIntent.getActivity(this, 1, saveIntent(this), PendingIntent.FLAG_IMMUTABLE)
            val cancel = PendingIntent.getService(
                this, 2, Intent(this, AutomationService::class.java).setAction(ACTION_CANCEL), PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(Notification.Action.Builder(null, "저장", save).build())
            builder.addAction(Notification.Action.Builder(null, "취소", cancel).build())
        } else {
            val pause = PendingIntent.getService(
                this, 3, Intent(this, AutomationService::class.java).setAction(ACTION_PAUSE), PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(Notification.Action.Builder(null, "끄기", pause).build())
        }
        return builder.build()
    }

    companion object {
        private const val CHANNEL = "automation"
        private const val ID = 1
        private const val PAUSED_ID = 2
        private const val ACTION_PAUSE = "com.jacky92q.autopreset.PAUSE"
        private const val ACTION_RESUME = "com.jacky92q.autopreset.RESUME"

        private fun createChannel(context: Context) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "자동화 실행 상태", NotificationManager.IMPORTANCE_LOW),
            )
        }

        /** 서비스 없이 떠 있는 "꺼짐" 알림. 배터리를 쓰지 않습니다. */
        fun showPaused(context: Context) {
            createChannel(context)
            val resume = PendingIntent.getForegroundService(
                context, 4, Intent(context, AutomationService::class.java).setAction(ACTION_RESUME),
                PendingIntent.FLAG_IMMUTABLE,
            )
            val open = PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
            )
            context.getSystemService(NotificationManager::class.java).notify(
                PAUSED_ID,
                Notification.Builder(context, CHANNEL)
                    .setSmallIcon(R.drawable.ic_stat)
                    .setContentTitle("AutoPreset 꺼짐")
                    .setContentText("설정은 그대로 두고 자동화만 멈췄어요")
                    .setOngoing(true)
                    .setContentIntent(open)
                    .addAction(Notification.Action.Builder(null, "켜기", resume).build())
                    .build(),
            )
        }
        private const val ACTION_CANCEL = "com.jacky92q.autopreset.CANCEL_CAPTURE"
        const val EXTRA_SAVE_CAPTURE = "saveCapture"

        private fun saveIntent(context: Context) = Intent(context, MainActivity::class.java)
            .putExtra(EXTRA_SAVE_CAPTURE, true)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)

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
