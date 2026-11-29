package cn.com.loshop.zhongyu_toolbox

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

/**
 * 让 MCP 在 App 退到后台后继续存活的 Android 前台服务。
 *
 * Dart 侧的 MCP HTTP 服务运行在 Flutter 引擎里，普通后台进程会被系统回收；
 * 这里用一个常驻通知的前台服务提升进程优先级，并在用户授权后显示一个可拖动
 * 的小悬浮窗，提醒 MCP 正在运行、点击可回到 App。
 */
class McpForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "zy_mcp_foreground"
        const val NOTIFICATION_ID = 7301

        const val ACTION_START = "cn.com.loshop.zhongyu_toolbox.mcp.START"
        const val ACTION_STOP = "cn.com.loshop.zhongyu_toolbox.mcp.STOP"
        const val ACTION_SET_OVERLAY =
            "cn.com.loshop.zhongyu_toolbox.mcp.SET_OVERLAY"

        const val EXTRA_PORT = "port"
        const val EXTRA_OVERLAY = "overlay"

        @Volatile
        private var instance: McpForegroundService? = null

        fun isRunning(): Boolean = instance != null

        /** 在服务运行时即时切换悬浮窗，不需要重启服务。 */
        fun updateOverlay(enabled: Boolean): Boolean {
            val service = instance ?: return false
            service.applyOverlay(enabled)
            return true
        }
    }

    private var port = 0
    private var overlayEnabled = false
    private var overlayView: View? = null
    private var overlayLabel: TextView? = null
    private var windowManager: WindowManager? = null
    private var overlayParams: WindowManager.LayoutParams? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForegroundAndSelf()
                return START_NOT_STICKY
            }

            ACTION_SET_OVERLAY -> {
                applyOverlay(intent.getBooleanExtra(EXTRA_OVERLAY, false))
            }

            ACTION_START, null -> {
                port = intent?.getIntExtra(EXTRA_PORT, 0) ?: 0
                overlayEnabled = intent?.getBooleanExtra(EXTRA_OVERLAY, false)
                    ?: overlayEnabled
                if (!startForegroundCompat()) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                applyOverlay(overlayEnabled)
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        hideOverlay()
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(
            CHANNEL_ID,
            "MCP 后台服务",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "保持 MCP 服务在后台运行，供 AI 客户端连接"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun startForegroundCompat(): Boolean {
        return try {
            val notification = buildNotification()
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (error: Exception) {
            // 厂商系统可能因为后台限制/权限拒绝启动前台服务；不崩溃，交给用户处理。
            Log.e("McpForegroundService", "startForeground failed", error)
            false
        }
    }

    private fun buildNotification(): Notification {
        val contentIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            contentIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("MCP 服务运行中")
            .setContentText(
                if (port > 0) {
                    "端口 $port · 点击返回中育Toolbox"
                } else {
                    "点击返回中育Toolbox"
                },
            )
            .setSmallIcon(R.drawable.ic_mcp_service)
            .setOngoing(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(pendingIntent)
            .build()
    }

    private fun applyOverlay(enabled: Boolean) {
        overlayEnabled = enabled
        if (enabled) {
            showOverlay()
        } else {
            hideOverlay()
        }
    }

    private fun showOverlay() {
        if (!Settings.canDrawOverlays(this)) {
            hideOverlay()
            return
        }
        val existing = overlayView
        if (existing != null) {
            overlayLabel?.text = overlayText()
            return
        }
        val manager = getSystemService(WINDOW_SERVICE) as? WindowManager ?: return

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(14), dp(7))
            background = GradientDrawable().apply {
                cornerRadius = dp(22).toFloat()
                setColor(Color.parseColor("#E61B1F24"))
                setStroke(dp(1), Color.parseColor("#4DFFFFFF"))
            }
            elevation = dp(6).toFloat()
        }
        val dot = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#4ADE80"))
            }
        }
        container.addView(
            dot,
            LinearLayout.LayoutParams(dp(8), dp(8)).apply {
                marginEnd = dp(8)
            },
        )
        val label = TextView(this).apply {
            text = overlayText()
            setTextColor(Color.WHITE)
            textSize = 12f
            includeFontPadding = false
        }
        container.addView(label)
        overlayLabel = label

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(12)
            y = dp(88)
        }

        container.setOnTouchListener(makeDragListener(manager, params))
        try {
            manager.addView(container, params)
            overlayView = container
            windowManager = manager
            overlayParams = params
        } catch (error: Exception) {
            Log.e("McpForegroundService", "add overlay failed", error)
            overlayView = null
            windowManager = null
            overlayParams = null
            overlayLabel = null
        }
    }

    private fun hideOverlay() {
        val view = overlayView
        overlayView = null
        overlayLabel = null
        overlayParams = null
        val manager = windowManager
        windowManager = null
        if (view != null && manager != null) {
            try {
                manager.removeView(view)
            } catch (_: Exception) {
                // 窗口可能已经因为权限撤销被系统移除
            }
        }
    }

    private fun overlayText(): String {
        return if (port > 0) "MCP 运行中 · $port" else "MCP 运行中"
    }

    private fun makeDragListener(
        manager: WindowManager,
        params: WindowManager.LayoutParams,
    ): View.OnTouchListener {
        var startX = 0
        var startY = 0
        var downX = 0f
        var downY = 0f
        var moved = false
        return View.OnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    downX = event.rawX
                    downY = event.rawY
                    moved = false
                    true
                }

                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downX).toInt()
                    val dy = (event.rawY - downY).toInt()
                    if (abs(dx) > dp(4) || abs(dy) > dp(4)) moved = true
                    params.x = startX + dx
                    params.y = startY + dy
                    try {
                        manager.updateViewLayout(view, params)
                    } catch (_: Exception) {
                        // 窗口被系统回收时忽略
                    }
                    true
                }

                MotionEvent.ACTION_UP -> {
                    if (!moved) openApp()
                    true
                }

                else -> false
            }
        }
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            // 某些系统在后台限制启动 Activity；通知点击仍可进入
        }
    }

    private fun stopForegroundAndSelf() {
        hideOverlay()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
            // ignore
        }
        stopSelf()
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }
}
