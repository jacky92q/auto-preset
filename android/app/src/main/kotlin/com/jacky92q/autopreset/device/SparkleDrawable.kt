package com.jacky92q.autopreset.device

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Shader
import android.graphics.drawable.Drawable

/** 그라데이션 원 위의 반짝임(✦) 아이콘. */
class SparkleDrawable : Drawable() {
    private val circle = Paint(Paint.ANTI_ALIAS_FLAG)
    private val star = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
    private val path = Path()

    override fun onBoundsChange(bounds: Rect) {
        circle.shader = LinearGradient(
            bounds.left.toFloat(), bounds.bottom.toFloat(), bounds.right.toFloat(), bounds.top.toFloat(),
            intArrayOf(Color.rgb(66, 133, 244), Color.rgb(155, 114, 203), Color.rgb(232, 112, 140)),
            null, Shader.TileMode.CLAMP,
        )
        val size = bounds.width().toFloat()
        path.reset()
        addStar(bounds.left + size * 0.44f, bounds.top + size * 0.55f, size * 0.30f)
        addStar(bounds.left + size * 0.71f, bounds.top + size * 0.29f, size * 0.14f)
    }

    private fun addStar(x: Float, y: Float, r: Float) {
        val c = r * 0.14f
        path.moveTo(x, y - r)
        path.quadTo(x + c, y - c, x + r, y)
        path.quadTo(x + c, y + c, x, y + r)
        path.quadTo(x - c, y + c, x - r, y)
        path.quadTo(x - c, y - c, x, y - r)
        path.close()
    }

    override fun draw(canvas: Canvas) {
        canvas.drawCircle(bounds.exactCenterX(), bounds.exactCenterY(), bounds.width() / 2f, circle)
        canvas.drawPath(path, star)
    }

    override fun setAlpha(alpha: Int) {
        circle.alpha = alpha
        star.alpha = alpha
    }

    override fun setColorFilter(colorFilter: ColorFilter?) {
        circle.colorFilter = colorFilter
        star.colorFilter = colorFilter
    }

    @Deprecated("Deprecated in Java")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
}
