package cn.com.loshop.zhongyu_toolbox.pluginhost

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.util.Log
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * 插件主机：常驻进程，负责
 * 1) 接收主 App 传来的插件 zip（ParcelFileDescriptor）；
 * 2) 解压、chmod、按 ABI 启动插件可执行文件；
 * 3) 开一个 loopback TCP 端口，把插件 stdin/stdout 原样泵给主 App；
 * 4) 1×1 悬浮窗 + 前台服务保活。
 *
 * 插件主机不解析 NDJSON，只做字节转发。
 */
class PluginHostService : Service() {

    private val sessions = ConcurrentHashMap<String, Session>()
    private lateinit var overlay: OverlayController

    override fun onCreate() {
        super.onCreate()
        running = true
        overlay = OverlayController(this)
        createNotificationChannel()
        startForegroundSafely()
        overlay.showIfPermitted()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundSafely()
        overlay.showIfPermitted()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        overlay.hide()
        sessions.values.forEach { it.close() }
        sessions.clear()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder = binder

    private val binder = object : IPluginHost.Stub() {
        override fun ping(): Boolean {
            requireTrustedCaller()
            return true
        }

        override fun openSession(packageZip: ParcelFileDescriptor?, args: Array<String>?): String {
            requireTrustedCaller()
            val zip = packageZip ?: throw IllegalArgumentException("packageZip 为空")
            return open(zip)
        }

        override fun closeSession(sessionId: String?) {
            requireTrustedCaller()
            sessionId?.let { sessions.remove(it)?.close() }
        }
    }

    private fun requireTrustedCaller() {
        val caller = Binder.getCallingUid()
        if (caller == android.os.Process.myUid()) return
        val match = packageManager.checkSignatures(caller, android.os.Process.myUid())
        if (match != PackageManager.SIGNATURE_MATCH) {
            throw SecurityException("调用方与插件主机签名不一致")
        }
    }

    private fun open(packageZip: ParcelFileDescriptor): String {
        val sessionId = UUID.randomUUID().toString()
        val workDir = File(filesDir, "plugins/$sessionId")
        if (workDir.exists()) workDir.deleteRecursively()
        workDir.mkdirs()

        var process: Process? = null
        var server: ServerSocket? = null
        try {
            val extracted = ParcelFileDescriptor.AutoCloseInputStream(packageZip).use { stream ->
                PluginArchive.extract(stream, workDir)
            }
            if (!extracted.binary.setExecutable(true, false)) {
                throw IllegalStateException("无法给插件设置可执行权限")
            }

            val dataDir = File(filesDir, "plugin_data/$sessionId")
            dataDir.mkdirs()

            process = ProcessBuilder(listOf(extracted.binary.absolutePath))
                .directory(filesDir)
                .redirectErrorStream(false)
                .start()

            server = ServerSocket(0, 1, InetAddress.getByName("127.0.0.1")).apply {
                soTimeout = 15_000
            }
            val token = UUID.randomUUID().toString().replace("-", "")
            val session = Session(sessionId, process, server, token, workDir)
            sessions[sessionId] = session
            session.start()

            return JSONObject()
                .put("sessionId", sessionId)
                .put("port", server.localPort)
                .put("token", token)
                .put("dataDir", dataDir.absolutePath)
                .toString()
        } catch (error: Throwable) {
            Log.e(TAG, "openSession 失败", error)
            runCatching { process?.destroy() }
            runCatching { server?.close() }
            runCatching { workDir.deleteRecursively() }
            throw error
        }
    }

    private fun pluginIdOf(args: List<String>): String {
        val index = args.indexOf("--plugin")
        val raw = if (index >= 0 && index + 1 < args.size) args[index + 1] else "unknown"
        return raw.replace(Regex("[^a-zA-Z0-9._-]"), "_").ifEmpty { "unknown" }
    }

    private fun addIfMissing(command: MutableList<String>, flag: String, value: String) {
        if (command.contains(flag)) return
        command += flag
        command += value
    }

    // ---------------------------------------------------------------- session

    private inner class Session(
        private val id: String,
        private val process: Process,
        private val server: ServerSocket,
        private val token: String,
        private val workDir: File,
    ) {
        private val closed = AtomicBoolean(false)
        @Volatile
        private var socket: Socket? = null

        fun start() {
            thread(name = "zytb-accept-$id") {
                try {
                    val client = server.accept()
                    client.soTimeout = 10_000
                    val input = BufferedInputStream(client.getInputStream())
                    val received = readLine(input)
                    if (received != token) {
                        throw SecurityException("插件主机 token 不匹配")
                    }
                    client.soTimeout = 0
                    socket = client
                    val output = BufferedOutputStream(client.getOutputStream())

                    thread(name = "zytb-out-$id") {
                        try {
                            process.inputStream.use { it.copyTo(output) }
                        } catch (error: IOException) {
                            Log.w(TAG, "[$id] 插件输出结束: ${error.message}")
                        } finally {
                            runCatching { output.flush() }
                            close()
                        }
                    }
                    thread(name = "zytb-in-$id") {
                        try {
                            input.copyTo(process.outputStream)
                        } catch (error: IOException) {
                            Log.w(TAG, "[$id] 插件输入结束: ${error.message}")
                        } finally {
                            runCatching { process.outputStream.close() }
                        }
                    }
                    thread(name = "zytb-err-$id") {
                        process.errorStream.bufferedReader().forEachLine {
                            Log.w(TAG, "[$id] $it")
                        }
                    }
                    process.waitFor()
                } catch (error: Throwable) {
                    Log.w(TAG, "[$id] 会话结束: ${error.message}")
                } finally {
                    close()
                }
            }
        }

        fun close() {
            if (!closed.compareAndSet(false, true)) return
            sessions.remove(id)
            runCatching { socket?.close() }
            runCatching { server.close() }
            runCatching { process.destroy() }
            runCatching { workDir.deleteRecursively() }
        }
    }

    private fun readLine(input: InputStream): String {
        val buffer = ByteArrayOutputStream()
        while (true) {
            val byte = input.read()
            if (byte == -1 || byte == '\n'.code) break
            if (byte != '\r'.code) buffer.write(byte)
            if (buffer.size() > 512) throw SecurityException("token 过长")
        }
        return buffer.toString("UTF-8")
    }

    // ------------------------------------------------------------- foreground

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(
            CHANNEL_ID,
            "插件主机",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "保持插件主机运行"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun startForegroundSafely() {
        try {
            val intent = Intent(this, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                this,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            val notification = builder
                .setSmallIcon(R.drawable.ic_pluginhost)
                .setContentTitle("插件主机运行中")
                .setContentText("负责任务：启动 Go 插件进程、转发 stdio")
                .setContentIntent(pending)
                .setOngoing(true)
                .build()
            startForeground(NOTIFICATION_ID, notification)
        } catch (error: Throwable) {
            Log.w(TAG, "startForeground 失败: ${error.message}")
        }
    }

    companion object {
        const val ACTION_START = "cn.com.loshop.zhongyu_toolbox.pluginhost.START"
        private const val TAG = "PluginHostService"
        private const val CHANNEL_ID = "plugin_host"
        private const val NOTIFICATION_ID = 0x5A17

        @Volatile
        var running: Boolean = false
            private set
    }
}


