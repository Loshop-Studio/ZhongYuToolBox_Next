package cn.com.loshop.zhongyu_toolbox

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val MCP_CHANNEL = "cn.com.loshop.zhongyu_toolbox/mcp_foreground"
        private const val VIDEO_CHANNEL = "cn.com.loshop.zhongyu_toolbox/video"
        private const val NOTIFICATION_REQUEST_CODE = 9301
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val videoChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VIDEO_CHANNEL,
        )
        val videoBridge = VideoBoardBridge(videoChannel)
        videoChannel.setMethodCallHandler { call, result ->
            videoBridge.handle(call, result)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MCP_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val port = call.argument<Int>("port") ?: 0
                    val overlay = call.argument<Boolean>("overlay") ?: false
                    result.success(startMcpForeground(port, overlay))
                }

                "stop" -> {
                    stopService(Intent(this, McpForegroundService::class.java))
                    result.success(true)
                }

                "isRunning" -> result.success(McpForegroundService.isRunning())

                "setOverlayEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    result.success(McpForegroundService.updateOverlay(enabled))
                }

                "hasOverlayPermission" -> result.success(Settings.canDrawOverlays(this))

                "requestOverlayPermission" -> {
                    result.success(requestOverlayPermission())
                }

                "requestNotificationPermission" -> {
                    result.success(requestNotificationPermission())
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun startMcpForeground(port: Int, overlay: Boolean): Boolean {
        requestNotificationPermission()
        val intent = Intent(this, McpForegroundService::class.java).apply {
            action = McpForegroundService.ACTION_START
            putExtra(McpForegroundService.EXTRA_PORT, port)
            putExtra(McpForegroundService.EXTRA_OVERLAY, overlay)
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (_: Exception) {
            // 前台服务被系统限制时，MCP 仍在 App 前台可用；状态页会提示。
            false
        }
    }

    private fun requestNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return true
        }
        return try {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                NOTIFICATION_REQUEST_CODE,
            )
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun requestOverlayPermission(): Boolean {
        if (Settings.canDrawOverlays(this)) return true
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                startActivity(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    },
                )
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}
