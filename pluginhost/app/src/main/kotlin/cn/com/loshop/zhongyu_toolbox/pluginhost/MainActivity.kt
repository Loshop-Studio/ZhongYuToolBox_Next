package cn.com.loshop.zhongyu_toolbox.pluginhost

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.io.File
import kotlin.concurrent.thread

/**
 * 插件主机设置页：只保留授权入口和状态。
 *
 * 打开页面就自动启动前台服务；主 App 打开插件页时也会拉起它。
 */
class MainActivity : Activity() {

    private lateinit var status: TextView
    private lateinit var subtitle: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(52, 64, 52, 52)
        }
        root.addView(TextView(this).apply {
            text = "插件主机"
            textSize = 26f
            setTextColor(Color.parseColor("#1B1F2A"))
        })
        subtitle = TextView(this).apply {
            text = "为 Go 插件提供原生执行环境"
            textSize = 14f
            setTextColor(Color.parseColor("#5B6472"))
            setPadding(0, 8, 0, 28)
        }
        root.addView(subtitle)

        status = TextView(this).apply {
            textSize = 18f
            setTextColor(Color.parseColor("#2B3A8F"))
            setPadding(28, 28, 28, 28)
            background = GradientDrawable().apply {
                cornerRadius = 20f
                setColor(Color.parseColor("#EEF1FF"))
            }
        }
        root.addView(status)

        root.addView(button("授予悬浮窗权限") { openOverlaySettings() })
        root.addView(button("忽略电池优化") { requestIgnoreBatteryOptimizations() })
        if (BuildConfig.DEBUG) {
            root.addView(button("运行 exec 自检（debug）") { runExecSelfTest() })
        }

        setContentView(ScrollView(this).apply { addView(root) })

        // 打开插件主机即启动常驻服务；失败也会在 onResume 重试。
        startHost()
    }

    override fun onResume() {
        super.onResume()
        updateStatus()
        if (!PluginHostService.running) {
            startHost()
        }
    }

    private fun button(label: String, action: () -> Unit): Button =
        Button(this).apply {
            text = label
            setOnClickListener { action() }
        }

    private fun updateStatus() {
        val overlay = Settings.canDrawOverlays(this)
        val battery = isIgnoringBatteryOptimizations()
        val version = try {
            packageManager.getPackageInfo(packageName, 0).versionName
        } catch (_: Throwable) {
            "?"
        }
        val running = PluginHostService.running
        status.text = buildString {
            append(if (running) "插件主机工作正常" else "插件主机未运行，正在启动…")
            append('\n')
            append("悬浮窗：").append(if (overlay) "已授权" else "未授权")
            append("　电池优化：").append(if (battery) "已忽略" else "未忽略")
            append("\n版本：").append(version).append(" · targetSdk 28")
        }
    }

    private fun openOverlaySettings() {
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName"),
                )
            )
        } catch (_: Throwable) {
            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION))
        }
    }

    private fun requestIgnoreBatteryOptimizations() {
        try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                )
            )
        } catch (_: Throwable) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val manager = getSystemService(PowerManager::class.java) ?: return false
        return manager.isIgnoringBatteryOptimizations(packageName)
    }

    private fun startHost() {
        val intent = Intent(this, PluginHostService::class.java)
            .setAction(PluginHostService.ACTION_START)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (_: Throwable) {
            // 前台服务被系统限制时，保持界面可用；打开主 App 会再次拉起。
        }
        Handler(Looper.getMainLooper()).postDelayed({ updateStatus() }, 500)
    }

    /**
     * debug 专用：把 assets 里的 Go probe 复制到 files/，chmod 后直接 exec。
     * 用来在真机上验证 targetSdk 28 的 W^X 豁免是否生效。
     */
    private fun runExecSelfTest() {
        status.text = "exec 自检中…"
        thread(name = "zytb-exec-probe") {
            val result = try {
                val abi = Build.SUPPORTED_ABIS.firstOrNull { candidate ->
                    runCatching { assets.open("probe/$candidate/probe").close() }.isSuccess
                }
                if (abi == null) {
                    "自检：当前 ABI（${Build.SUPPORTED_ABIS.joinToString()}）没有 probe"
                } else {
                    val target = File(filesDir, "probe-$abi")
                    assets.open("probe/$abi/probe").use { input ->
                        target.outputStream().use { output -> input.copyTo(output) }
                    }
                    check(target.setExecutable(true, false)) { "setExecutable 失败" }
                    val process = ProcessBuilder(target.absolutePath)
                        .redirectErrorStream(true)
                        .start()
                    val output = process.inputStream.bufferedReader().readText().trim()
                    val code = process.waitFor()
                    "自检：exec 成功（exit=$code）\n$output"
                }
            } catch (error: Throwable) {
                "自检失败：${error.javaClass.simpleName}: ${error.message}"
            }
            runOnUiThread {
                status.text = result
                AlertDialog.Builder(this)
                    .setTitle("exec 自检")
                    .setMessage(result)
                    .setPositiveButton("好", null)
                    .show()
            }
        }
    }
}
