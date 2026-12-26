package com.jacky92q.autopreset.device

import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Build
import android.view.Display
import android.view.WindowManager

/** 서비스에서 오버레이를 그릴 때 쓰는 화면 전용 컨텍스트. 띄울 때마다 새로 만들어 폴드 상태를 반영합니다. */
fun Context.overlayContext(): Context {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return this
    val display = getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY) ?: return this
    return createDisplayContext(display)
        .createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
}
