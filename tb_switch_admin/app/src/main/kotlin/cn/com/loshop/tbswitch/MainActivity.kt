package cn.com.loshop.tbswitch

import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsetsController
import android.widget.Toast
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/** 内置的管理员凭据（需求：写死在 App 里） */
private const val BASE_URL = "https://tbapi.loshop.com.cn"
private const val ADMIN_USER = "loshop"
private const val ADMIN_PASS = "manhattan"

private const val COL_RING = 0xFF7E9FCB.toInt()
private const val COL_TEXT_BLUE = 0xFF6589BC.toInt()
private const val COL_KNOB = 0xFF9FC2ED.toInt()
private const val COL_CHEVRON = 0xFF5E8FD4.toInt()
private const val COL_HINT = 0xFFB7C6D9.toInt()

class MainActivity : Activity() {

    private lateinit var switchView: SwitchView
    private val executor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        switchView = SwitchView(this)
        switchView.onToggle = { value -> setEnabled(value) }
        setContentView(switchView)

        applyLightStatusBar()
    }

    /**
     * 每次回到前台都拉一次最新状态：在网页 / 另一台设备上改过开关后，
     * 切回 App 就能看到真实值（之前只在 onCreate 拉，切回来是旧状态）。
     */
    override fun onResume() {
        super.onResume()
        loadState()
    }

    /**
     * 白色状态栏 + 深色图标。
     * 必须等 setContentView 之后（DecorView 已创建）再拿 insetsController，
     * 否则 Android 11 上 window.insetsController 会抛 NullPointerException。
     */
    private fun applyLightStatusBar() {
        window.statusBarColor = Color.WHITE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.decorView.post {
                window.insetsController?.setSystemBarsAppearance(
                    WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS,
                    WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                )
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        executor.shutdownNow()
    }

    private fun loadState() {
        // 只显示「同步中」，不锁触摸：上一次在 502 时，refresh 把 busy 一直占着，
        // 用户滑不动、看起来就是卡死。真正锁触摸的只有 toggle 进行中（busy）。
        switchView.setLoading(true)
        executor.execute {
            try {
                val token = login()
                val settings = request("GET", "/api/admin/settings", token = token)
                val enabled = settings.optBoolean("toolboxEnabled", true)
                runOnUiThread {
                    switchView.setState(enabled)
                    switchView.setLoading(false)
                    switchView.setMessage(null)
                }
            } catch (e: Exception) {
                runOnUiThread {
                    switchView.setLoading(false)
                    switchView.setMessage("读取失败：${e.message ?: "网络错误"}")
                }
            }
        }
    }

    private fun setEnabled(value: Boolean) {
        val previous = switchView.state ?: true
        switchView.setState(value)
        switchView.setBusy(true)
        executor.execute {
            try {
                val token = login()
                val body = JSONObject().put("toolboxEnabled", value)
                val data = request("POST", "/api/admin/settings", body = body, token = token)
                val actual = data.optBoolean("toolboxEnabled", value)
                runOnUiThread {
                    switchView.setState(actual)
                    switchView.setBusy(false)
                    switchView.setMessage(if (actual == value) null else "服务端返回的状态不一致")
                }
            } catch (e: Exception) {
                runOnUiThread {
                    switchView.setState(previous)
                    switchView.setBusy(false)
                    switchView.setMessage("操作失败：${e.message ?: "网络错误"}")
                    Toast.makeText(this, "操作失败，请重试", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    private fun login(): String {
        val body = JSONObject().put("user", ADMIN_USER).put("pass", ADMIN_PASS)
        val data = request("POST", "/api/admin/login", body = body)
        val token = data.optString("token", "")
        if (token.isEmpty()) throw RuntimeException("管理员登录失败")
        return token
    }

    private fun request(
        method: String,
        path: String,
        body: JSONObject? = null,
        token: String? = null,
    ): JSONObject {
        val conn = (URL(BASE_URL + path).openConnection() as HttpURLConnection)
        try {
            conn.requestMethod = method
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            conn.setRequestProperty("Content-Type", "application/json")
            if (token != null) conn.setRequestProperty("Authorization", "Bearer $token")
            if (body != null) {
                conn.doOutput = true
                conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
            if (code !in 200..299) {
                val msg = runCatching { JSONObject(text).optString("error") }.getOrDefault("")
                throw RuntimeException(msg.ifEmpty { "HTTP $code" })
            }
            return JSONObject(text)
        } finally {
            conn.disconnect()
        }
    }
}

/**
 * 整屏自绘：
 *   - 上方圆环 + 开启/关闭
 *   - 中间滑动开关（左 = 开启，右 = 关闭），内部 >>> / <<<
 *   - 下方提示文字
 */
class SwitchView(context: Context) : View(context) {

    var state: Boolean? = null
        private set

    var onToggle: ((Boolean) -> Unit)? = null

    private var busy = false
    private var loading = false
    private var message: String? = null

    /** 0 = 旋钮最左（开启），1 = 旋钮最右（关闭） */
    private var position = 0f
    private var dragging = false
    private var downX = 0f
    private var downPos = 0f

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rect = RectF()

    fun setState(value: Boolean) {
        state = value
        if (!dragging) position = if (value) 0f else 1f
        invalidate()
    }

    fun setBusy(value: Boolean) {
        busy = value
        invalidate()
    }

    fun setLoading(value: Boolean) {
        loading = value
        invalidate()
    }

    fun setMessage(text: String?) {
        message = text
        invalidate()
    }

    private fun s(): Float = width / 425f

    private fun sliderRect(): RectF {
        val sc = s()
        val w = 258f * sc
        val h = 62f * sc
        val left = (width - w) / 2f
        val top = height * 0.583f
        return RectF(left, top, left + w, top + h)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val sc = s()
        canvas.drawColor(Color.WHITE)

        val enabled = state ?: true

        // ---- 圆环 + 文字 ----
        val diameter = 250f * sc
        val cx = width / 2f
        val cy = height * 0.182f + diameter / 2f
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 3f * sc
        paint.color = COL_RING
        canvas.drawCircle(cx, cy, diameter / 2f - paint.strokeWidth / 2f, paint)

        paint.style = Paint.Style.FILL
        paint.color = COL_TEXT_BLUE
        paint.textAlign = Paint.Align.CENTER
        paint.textSize = 54f * sc
        paint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD_ITALIC)
        val label = if (enabled) "开启" else "关闭"
        val ty = cy - (paint.descent() + paint.ascent()) / 2f
        canvas.drawText(label, cx, ty, paint)
        paint.typeface = Typeface.DEFAULT

        // ---- 滑动开关 ----
        val sr = sliderRect()
        val radius = 10f * sc
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 3f * sc
        paint.color = COL_RING
        rect.set(sr)
        canvas.drawRoundRect(rect, radius, radius, paint)

        val knob = sr.height() - 4f * sc
        val maxLeft = sr.width() - knob - 2f * sc
        val knobLeft = sr.left + 1f * sc + position * maxLeft
        paint.style = Paint.Style.FILL
        paint.color = COL_KNOB
        rect.set(knobLeft, sr.top + 1f * sc, knobLeft + knob, sr.top + 1f * sc + knob)
        canvas.drawRoundRect(rect, 6f * sc, 6f * sc, paint)

        // ---- 箭头 ----
        paint.color = COL_CHEVRON
        paint.textSize = 30f * sc
        paint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        val arrows = if (enabled) ">>>" else "<<<"
        val ay = sr.centerY() - (paint.descent() + paint.ascent()) / 2f
        if (enabled) {
            canvas.drawText(arrows, sr.left + knob + 22f * sc + (sr.width() - knob - 36f * sc) / 2f, ay, paint)
        } else {
            canvas.drawText(arrows, sr.left + 22f * sc + (sr.width() - knob - 36f * sc) / 2f, ay, paint)
        }
        paint.typeface = Typeface.DEFAULT

        // ---- 提示文字 ----
        paint.color = COL_HINT
        paint.textSize = 16f * sc
        paint.textAlign = Paint.Align.CENTER
        paint.letterSpacing = 0.08f
        val hint = if (enabled) "已开启，滑动关闭" else "已关闭，滑动开启"
        canvas.drawText(hint, width / 2f, sr.bottom + 14f * sc + 16f * sc, paint)
        paint.letterSpacing = 0f

        if (message != null) {
            paint.textSize = 12f * sc
            paint.color = Color.RED
            canvas.drawText(message!!, width / 2f, sr.bottom + 14f * sc + 16f * sc + 24f * sc, paint)
        } else if (loading) {
            paint.textSize = 12f * sc
            paint.color = COL_HINT
            canvas.drawText("同步中…", width / 2f, sr.bottom + 14f * sc + 16f * sc + 24f * sc, paint)
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val sc = s()
        val sr = sliderRect()
        val knob = sr.height() - 4f * sc
        val maxLeft = sr.width() - knob - 2f * sc

        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                if (busy) return false
                if (event.x >= sr.left - 10 * sc && event.x <= sr.right + 10 * sc &&
                    event.y >= sr.top - 20 * sc && event.y <= sr.bottom + 20 * sc
                ) {
                    dragging = true
                    downX = event.x
                    downPos = position
                    return true
                }
            }
            MotionEvent.ACTION_MOVE -> {
                if (dragging) {
                    position = (downPos + (event.x - downX) / maxLeft).coerceIn(0f, 1f)
                    invalidate()
                    return true
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (dragging) {
                    dragging = false
                    val current = state ?: true
                    if (event.actionMasked == MotionEvent.ACTION_UP) {
                        val target = position < 0.5f  // 左=开启，右=关闭
                        if (target != current) {
                            position = if (target) 0f else 1f
                            invalidate()
                            onToggle?.invoke(target)
                            return true
                        }
                    }
                    position = if (current) 0f else 1f
                    invalidate()
                    return true
                }
            }
        }
        return super.onTouchEvent(event)
    }
}
