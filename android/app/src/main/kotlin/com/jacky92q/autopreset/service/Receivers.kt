package com.jacky92q.autopreset.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.jacky92q.autopreset.device.DeviceMonitor

/** 재부팅·앱 업데이트 후 마스터 스위치가 켜져 있으면 다시 시작합니다. */
class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val expected = intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        if (!expected) return
        CaptureSession(context).cancel()
        val controller = AutomationController.get(context)
        if (controller.enabled) AutomationService.start(context)
        if (controller.paused) AutomationService.showPaused(context)
    }
}

class TimeAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val controller = AutomationController.get(context)
        if (!controller.enabled) return
        controller.evaluate(DeviceMonitor.get(context).snapshot(), immediate = true)
        AutomationService.start(context)
    }
}
