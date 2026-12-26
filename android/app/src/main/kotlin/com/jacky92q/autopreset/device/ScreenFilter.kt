package com.jacky92q.autopreset.device

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.hardware.input.InputManager
import android.os.Build
import android.provider.Settings
import android.util.Log
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout

/**
 * 화면 위에 반투명 층을 덮는 블루라이트 필터와 추가 어둡게.
 * 삼성의 "편안하게 화면 보기" 는 일반 앱이 켤 수 없어 직접 그립니다(메인 스레드 전용).
 */
class ScreenFilter private constructor(private val context: Context) {
    private val prefs = context.getSharedPreferences("filter", Context.MODE_PRIVATE)
    private var windows: WindowManager? = null
    private var view: FrameLayout? = null

    /** [key] 는 "filter" 또는 "dim", 값은 0..100. */
    fun strength(key: String): Int = prefs.getInt(key, 0)

    fun set(key: String, strength: Int): Boolean {
        if (strength > 0 && !Settings.canDrawOverlays(context)) return false
        prefs.edit().putInt(key, strength.coerceIn(0, 100)).apply()
        sync()
        return true
    }

    fun clear() {
        prefs.edit().clear().apply()
        hide()
    }

    /** 저장된 세기에 맞춰 화면을 갱신합니다. */
    fun sync() {
        val filter = strength("filter")
        val dim = strength("dim")
        if ((filter == 0 && dim == 0) || !Settings.canDrawOverlays(context)) return hide()
        val layers = view ?: create() ?: return
        layers.getChildAt(0).setBackgroundColor(Color.argb(filter * 130 / 100, 255, 138, 0))
        layers.getChildAt(1).setBackgroundColor(Color.argb(dim * 180 / 100, 0, 0, 0))
    }

    /** 값은 남기고 화면에서만 내립니다. */
    fun hide() {
        view?.let { v -> runCatching { windows?.removeViewImmediate(v) } }
        view = null
    }

    @SuppressLint("InlinedApi")
    private fun create(): FrameLayout? = runCatching {
        val ui = context.overlayContext()
        val manager = ui.getSystemService(WindowManager::class.java)
        val layers = FrameLayout(ui).apply {
            addView(View(ui))
            addView(View(ui))
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        )
        // Android 12 부터는 이 값보다 불투명한 창 아래로 터치가 전달되지 않습니다.
        params.alpha = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(InputManager::class.java).maximumObscuringOpacityForTouch
        } else {
            0.8f
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            params.fitInsetsTypes = 0
            params.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        }
        manager.addView(layers, params)
        windows = manager
        view = layers
        layers
    }.onFailure { Log.w("AutoPreset", "screen filter failed", it) }.getOrNull()

    companion object {
        @SuppressLint("StaticFieldLeak") // applicationContext 만 보관합니다.
        private var instance: ScreenFilter? = null

        fun get(context: Context): ScreenFilter =
            instance ?: ScreenFilter(context.applicationContext).also { instance = it }
    }
}
