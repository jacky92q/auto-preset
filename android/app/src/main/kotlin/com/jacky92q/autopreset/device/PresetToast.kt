package com.jacky92q.autopreset.device

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.OvershootInterpolator
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast

/**
 * "다른 앱 위에 표시" 권한이 있으면 직접 그린 알약 모양 토스트를, 없으면 시스템 토스트를 띄웁니다.
 * (Android 11 부터 백그라운드 앱은 Toast 에 커스텀 뷰를 쓸 수 없어 오버레이를 사용합니다.)
 * 메인 스레드 전용.
 */
class PresetToast(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private var windows: WindowManager? = null
    private var current: View? = null

    fun show(message: String, success: Boolean) {
        // 화면이 꺼져 있으면 볼 수 없으므로 띄우지 않습니다.
        if (!context.getSystemService(PowerManager::class.java).isInteractive) return
        remove()
        if (Settings.canDrawOverlays(context) && showOverlay(message, success)) return
        Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
    }

    /**
     * 등장 효과는 시스템의 창 애니메이션을 씁니다. 뷰를 투명하게 시작해 앱 애니메이터로 띄우면,
     * 앱 화면이 없는 상태에서 애니메이터가 멈춰 창만 붙고 아무것도 안 보일 수 있습니다.
     */
    private fun showOverlay(message: String, success: Boolean): Boolean = runCatching {
        val ui = context.overlayContext()
        val manager = ui.getSystemService(WindowManager::class.java)
        val view = build(ui, message, success)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            // 토스트 바깥의 터치와 키 입력은 아래 앱으로 그대로 전달됩니다.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = dp(32)
            windowAnimations = android.R.style.Animation_Toast
        }
        view.setOnClickListener { remove() }
        manager.addView(view, params)
        windows = manager
        current = view
        handler.postDelayed({ remove() }, VISIBLE_MS)
    }.onFailure { Log.w("AutoPreset", "overlay toast failed", it) }.isSuccess

    /** 흑백 테마: 다크 모드에서는 흰 알약, 라이트 모드에서는 검은 알약. */
    private fun build(context: Context, message: String, success: Boolean): LinearLayout {
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        val dark = night == Configuration.UI_MODE_NIGHT_YES
        val background = if (dark) Color.WHITE else Color.BLACK
        val foreground = if (dark) Color.BLACK else Color.WHITE

        val icon: View = if (success) {
            View(context).apply {
                this.background = SparkleDrawable()
                animate().rotationBy(360f).setStartDelay(150).setDuration(600)
                    .setInterpolator(OvershootInterpolator(1.5f)).start()
            }
        } else {
            TextView(context).apply {
                text = "!"
                textSize = 14f
                gravity = Gravity.CENTER
                setTextColor(background)
                this.background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(foreground)
                }
            }
        }
        val label = TextView(context).apply {
            text = message
            textSize = 14f
            maxLines = 2
            maxWidth = dp(260)
            ellipsize = TextUtils.TruncateAt.END
            setTextColor(foreground)
        }
        val pill = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(10), dp(10), dp(18), dp(10))
            this.background = GradientDrawable().apply {
                cornerRadius = dp(28).toFloat()
                setColor(background)
                setStroke(dp(1), Color.GRAY)
            }
            elevation = dp(6).toFloat()
            addView(icon, LinearLayout.LayoutParams(dp(28), dp(28)).apply { marginEnd = dp(10) })
            addView(label)
        }
        // 바깥 여백은 그림자와 튀는 애니메이션이 잘리지 않게 합니다.
        return LinearLayout(context).apply {
            setPadding(dp(16), dp(16), dp(16), dp(16))
            clipToPadding = false
            addView(pill)
        }
    }

    private fun remove() {
        handler.removeCallbacksAndMessages(null)
        current?.let { runCatching { windows?.removeView(it) } }
        current = null
    }

    private fun dp(value: Int): Int = (value * context.resources.displayMetrics.density).toInt()

    private companion object {
        const val VISIBLE_MS = 2_500L
    }
}
