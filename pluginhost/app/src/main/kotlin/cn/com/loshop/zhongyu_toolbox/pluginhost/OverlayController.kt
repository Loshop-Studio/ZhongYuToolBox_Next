package cn.com.loshop.zhongyu_toolbox.pluginhost

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager

/**
 * 1×1 透明悬浮窗，仅用于把进程抬到 perceptible 优先级。
 * 不接收触摸、不抢焦点，权限缺失/进程重启时由 Service 重新调用。
 */
class OverlayController(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private val windowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var view: View? = null

    fun showIfPermitted() {
        if (!Settings.canDrawOverlays(context)) return
        handler.post {
            if (view != null) return@post
            val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }
            val params = WindowManager.LayoutParams(
                1,
                1,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = 0
                y = 0
            }
            val overlay = View(context).apply { setBackgroundColor(Color.TRANSPARENT) }
            try {
                windowManager.addView(overlay, params)
                view = overlay
            } catch (error: Throwable) {
                Log.w(TAG, "添加悬浮窗失败", error)
            }
        }
    }

    fun hide() {
        handler.post {
            val current = view ?: return@post
            view = null
            try {
                windowManager.removeView(current)
            } catch (error: Throwable) {
                Log.w(TAG, "移除悬浮窗失败", error)
            }
        }
    }

    private companion object {
        const val TAG = "PluginHostOverlay"
    }
}
