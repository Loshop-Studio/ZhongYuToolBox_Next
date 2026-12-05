package cn.com.loshop.zhongyu_toolbox

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val MCP_CHANNEL = "cn.com.loshop.zhongyu_toolbox/mcp_foreground"
        private const val VIDEO_CHANNEL = "cn.com.loshop.zhongyu_toolbox/video"
        private const val APP_CHANNEL = "zhongyu_toolbox/app"
        private const val APP_TAG = "TBToolbox"
        private const val NOTIFICATION_REQUEST_CODE = 9301
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        RuntimeInfoBridge.register(
            flutterEngine.dartExecutor.binaryMessenger,
            this,
        )
        PluginHostBridge.init(this, flutterEngine)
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
            APP_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    try {
                        Log.i(APP_TAG, "installApk request: $path")
                        installApk(path)
                        result.success(true)
                    } catch (error: Exception) {
                        Log.e(APP_TAG, "installApk failed: ${error.message}", error)
                        result.error(
                            "install_failed",
                            error.message ?: error.toString(),
                            null,
                        )
                    }
                }

                else -> result.notImplemented()
            }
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

    private fun requestOverlayPermission(): Boolean {        if (Settings.canDrawOverlays(this)) return true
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

    /// 拉起系统安装器安装已下载的 APK（走 FileProvider，适配 Android 7+）
    private fun installApk(path: String) {
        if (path.isEmpty()) throw IllegalArgumentException("更新包路径为空")
        val file = File(path)
        if (!file.exists() || file.length() == 0L) {
            throw IllegalArgumentException("更新包不存在或为空：$path")
        }
        Log.i(APP_TAG, "apk size=${file.length()}")

        // Android 8+ 必须允许本应用「安装未知应用」，否则系统会直接拒绝且没有任何提示
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            Log.w(APP_TAG, "canRequestPackageInstalls=false，跳转授权页")
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: Exception) {
                // 打不开设置页也没关系，下面的异常会把原因告诉用户
            }
            throw IllegalStateException(
                "请先允许「安装未知应用」，再回来点一次「下载更新」",
            )
        }

        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        Log.i(APP_TAG, "install uri=$uri")
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }
}

