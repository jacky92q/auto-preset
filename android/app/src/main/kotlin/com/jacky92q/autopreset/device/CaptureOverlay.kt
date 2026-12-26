package com.jacky92q.autopreset.device

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

/** 다른 앱 위에 떠 있는 [저장 / 취소] 버튼. 끌어서 옮길 수 있습니다. */
class CaptureOverlay(
    private val context: Context,
    private val onSave: () -> Unit,
    private val onCancel: () -> Unit,
) {
    private var windows: WindowManager? = null
    private var view: View? = null

    fun show() {
        if (view != null || !Settings.canDrawOverlays(context)) return
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = dp(12)
            y = dp(96)
        }
        val ui = context.overlayContext()
        val manager = ui.getSystemService(WindowManager::class.java)
        windows = manager
        val pill = LinearLayout(ui).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(6), dp(6), dp(6), dp(6))
            background = GradientDrawable().apply {
                cornerRadius = dp(30).toFloat()
                setColor(Color.argb(235, 17, 17, 17))
                setStroke(dp(1), Color.GRAY)
            }
        }
        val icon = View(ui).apply { background = SparkleDrawable() }
        val save = button("저장")
        val cancel = button("✕")
        pill.addView(icon, LinearLayout.LayoutParams(dp(36), dp(36)))
        pill.addView(save)
        pill.addView(cancel)

        save.setOnClickListener { onSave() }
        cancel.setOnClickListener { onCancel() }
        listOf(pill, icon).forEach { drag(it, pill, params) }

        runCatching { manager.addView(pill, params) }.onSuccess { view = pill }
    }

    fun hide() {
        view?.let { runCatching { windows?.removeViewImmediate(it) } }
        view = null
    }

    private fun button(label: String) = TextView(context).apply {
        text = label
        textSize = 15f
        gravity = Gravity.CENTER
        minWidth = dp(48)
        minHeight = dp(48)
        setPadding(dp(10), 0, dp(10), 0)
        setTextColor(Color.WHITE)
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun drag(handle: View, window: View, params: WindowManager.LayoutParams) {
        val slop = ViewConfiguration.get(context).scaledTouchSlop
        var startX = 0f
        var startY = 0f
        var originX = 0
        var originY = 0
        handle.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = e.rawX
                    startY = e.rawY
                    originX = params.x
                    originY = params.y
                }
                MotionEvent.ACTION_MOVE -> if (abs(e.rawX - startX) > slop || abs(e.rawY - startY) > slop) {
                    // gravity 가 END 이므로 x 는 방향이 반대입니다.
                    params.x = originX - (e.rawX - startX).toInt()
                    params.y = originY + (e.rawY - startY).toInt()
                    runCatching { windows?.updateViewLayout(window, params) }
                }
            }
            true
        }
    }

    private fun dp(value: Int): Int = (value * context.resources.displayMetrics.density).toInt()
}
