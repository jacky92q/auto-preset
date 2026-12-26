package com.jacky92q.autopreset

import android.content.Intent
import com.jacky92q.autopreset.service.AutomationService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var bridge: PlatformBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = PlatformBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        handleSave(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleSave(intent)
    }

    private fun handleSave(intent: Intent?) {
        if (intent?.getBooleanExtra(AutomationService.EXTRA_SAVE_CAPTURE, false) != true) return
        intent.removeExtra(AutomationService.EXTRA_SAVE_CAPTURE)
        bridge?.finishCapture(save = true)
    }

    override fun onStart() {
        super.onStart()
        bridge?.setVisible(true)
    }

    override fun onStop() {
        bridge?.setVisible(false)
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.dispose()
        bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
