package cn.com.loshop.zhongyu_toolbox

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.ParcelFileDescriptor
import cn.com.loshop.zhongyu_toolbox.pluginhost.IPluginHost
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 主 App ↔ PluginHost APK 的桥。
 *
 * - 负责绑定签名级 AIDL 服务；
 * - 把插件 zip 的 PFD 交给插件主机，拿回 port/token；
 * - 首次进入插件页时从 assets 安装插件主机。
 */
object PluginHostBridge {
    private const val HOST_PACKAGE = "cn.com.loshop.zhongyu_toolbox.pluginhost"
    private const val HOST_ACTION = "$HOST_PACKAGE.PluginHostService"
    private const val CHANNEL = "zytb/plugin_host"

    private lateinit var appContext: Context
    private var channel: MethodChannel? = null
    private var service: IPluginHost? = null
    private var binding = false
    private val pending = mutableListOf<(IPluginHost?) -> Unit>()

    private val connection = object : android.content.ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: android.os.IBinder?) {
            service = IPluginHost.Stub.asInterface(binder)
            binding = false
            val callbacks = pending.toList()
            pending.clear()
            callbacks.forEach { it(service) }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            service = null
        }
    }

    fun init(context: Context, engine: FlutterEngine) {
        appContext = context.applicationContext
        val messenger = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel = messenger
        messenger.setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isInstalled" -> result.success(isInstalled())
            "install" -> installFromAssets(result)
            "open" -> {
                val zipPath = call.argument<String>("zipPath")
                val args = call.argument<List<String>>("args") ?: emptyList()
                if (zipPath.isNullOrBlank()) {
                    result.error("bad_args", "缺少 zipPath", null)
                    return
                }
                openSession(zipPath, args, result)
            }
            "close" -> {
                val sessionId = call.argument<String>("sessionId")
                if (sessionId != null) {
                    runCatching { service?.closeSession(sessionId) }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun isInstalled(): Boolean {
        return try {
            appContext.packageManager.getPackageInfo(HOST_PACKAGE, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun bind(onReady: (IPluginHost?) -> Unit) {
        service?.let {
            onReady(it)
            return
        }
        pending.add(onReady)
        if (binding) return
        binding = true
        val intent = Intent(HOST_ACTION).setPackage(HOST_PACKAGE)
        val ok = appContext.bindService(intent, connection, Context.BIND_AUTO_CREATE)
        if (!ok) {
            binding = false
            val callbacks = pending.toList()
            pending.clear()
            callbacks.forEach { it(null) }
        }
    }

    private fun ensureStarted() {
        try {
            val intent = Intent(HOST_ACTION).setPackage(HOST_PACKAGE)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                appContext.startForegroundService(intent)
            } else {
                appContext.startService(intent)
            }
        } catch (_: Exception) {
            // 主 App 不在前台时系统可能拒绝；AIDL 绑定仍会尝试拉起。
        }
    }

    private fun openSession(zipPath: String, args: List<String>, result: MethodChannel.Result) {
        ensureStarted()
        bind { host ->
            if (host == null) {
                result.error("host_missing", "插件主机未安装或签名不匹配", null)
                return@bind
            }
            var descriptor: ParcelFileDescriptor? = null
            try {
                descriptor = ParcelFileDescriptor.open(
                    File(zipPath),
                    ParcelFileDescriptor.MODE_READ_ONLY,
                )
                val json = host.openSession(descriptor, args.toTypedArray())
                result.success(json)
            } catch (error: Exception) {
                result.error("open_failed", error.message, null)
            } finally {
                runCatching { descriptor?.close() }
            }
        }
    }

    private fun installFromAssets(result: MethodChannel.Result) {
        try {
            val apk = File(appContext.cacheDir, "pluginhost.apk")
            appContext.assets.open("pluginhost/pluginhost.apk").use { input ->
                apk.outputStream().use { output -> input.copyTo(output) }
            }
            val installer = appContext.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL,
            )
            val sessionId = installer.createSession(params)
            installer.openSession(sessionId).use { session ->
                apk.inputStream().use { input ->
                    session.openWrite("pluginhost", 0, apk.length()).use { output ->
                        input.copyTo(output)
                        session.fsync(output)
                    }
                }
                val callbackIntent = Intent(appContext, InstallReceiver::class.java)
                val flags = if (Build.VERSION.SDK_INT >= 31) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                val pendingIntent = PendingIntent.getBroadcast(
                    appContext,
                    sessionId,
                    callbackIntent,
                    flags,
                )
                session.commit(pendingIntent.intentSender)
            }
            result.success(true)
        } catch (error: Exception) {
            result.error("install_failed", error.message, null)
        }
    }
}

class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
        if (status != PackageInstaller.STATUS_SUCCESS) {
            val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
            android.util.Log.w("PluginHostBridge", "install failed: $message")
        }
    }
}

