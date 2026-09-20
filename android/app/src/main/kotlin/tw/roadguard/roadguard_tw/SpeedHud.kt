package tw.roadguard.roadguard_tw

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

class SpeedHud private constructor(private val app: Context) {
    private val wm = app.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var view: LinearLayout? = null
    private var speedView: TextView? = null
    private var limitView: TextView? = null
    private var distView: TextView? = null
    var onEvent: ((String) -> Unit)? = null

    fun isShowing(): Boolean = view != null

    @SuppressLint("ClickableViewAccessibility")
    fun show() {
        if (view != null) return
        val d = app.resources.displayMetrics.density
        fun dp(v: Int) = (v * d).toInt()

        val bg = GradientDrawable().apply {
            setColor(0xF214181F.toInt())
            cornerRadius = 18 * d
            setStroke(dp(1), 0xFF1E242C.toInt())
        }

        val speed = TextView(app).apply {
            text = "0"
            setTextColor(0xFFF4F6F8.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 36f)
            typeface = Typeface.DEFAULT_BOLD
            letterSpacing = -0.03f
        }
        val unit = TextView(app).apply {
            text = "km/h"
            setTextColor(0xFF5B6472.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        val limit = TextView(app).apply {
            text = "LIMIT  —"
            setTextColor(0xFF8B939E.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        val dist = TextView(app).apply {
            text = "DIST  —"
            setTextColor(0xFF8B939E.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }

        val header = LinearLayout(app).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val title = TextView(app).apply {
            text = "FLOAT"
            setTextColor(0xFF5B6472.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f)
            letterSpacing = 0.12f
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val close = TextView(app).apply {
            text = "×"
            setTextColor(0xFF8B939E.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            setPadding(dp(8), 0, 0, 0)
        }
        header.addView(title)
        header.addView(close)

        val card = LinearLayout(app).apply {
            orientation = LinearLayout.VERTICAL
            background = bg
            setPadding(dp(12), dp(8), dp(12), dp(12))
            addView(header)
            addView(speed)
            addView(unit)
            addView(limit)
            addView(dist)
            elevation = 12 * d
        }

        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = dp(12)
            y = dp(120)
        }

        var lastX = 0
        var lastY = 0
        var startX = 0
        var startY = 0
        card.setOnTouchListener { v, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    lastX = e.rawX.toInt()
                    lastY = e.rawY.toInt()
                    startX = lastX
                    startY = lastY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX.toInt() - lastX
                    val dy = e.rawY.toInt() - lastY
                    lastX = e.rawX.toInt()
                    lastY = e.rawY.toInt()
                    lp.x = (lp.x - dx).coerceAtLeast(0)
                    lp.y = (lp.y + dy).coerceAtLeast(0)
                    try {
                        wm.updateViewLayout(v, lp)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (kotlin.math.abs(e.rawX.toInt() - startX) < 12 &&
                        kotlin.math.abs(e.rawY.toInt() - startY) < 12
                    ) {
                        restoreApp()
                    }
                    true
                }
                else -> false
            }
        }

        close.setOnClickListener { dismiss() }

        try {
            wm.addView(card, lp)
            view = card
            speedView = speed
            limitView = limit
            distView = dist
        } catch (_: Exception) {
            view = null
        }
    }

    fun hide() {
        val v = view ?: return
        try {
            wm.removeView(v)
        } catch (_: Exception) {
        }
        view = null
        speedView = null
        limitView = null
        distView = null
    }

    fun dismiss() {
        hide()
        onEvent?.invoke("overlayDismissed")
    }

    private fun restoreApp() {
        hide()
        onEvent?.invoke("overlayDismissed")
        val launch = app.packageManager.getLaunchIntentForPackage(app.packageName)
        launch?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        if (launch != null) app.startActivity(launch)
    }

    fun update(speed: Int, limit: Int?, dist: Int?, over: Boolean) {
        val color = when {
            over -> 0xFFF87171.toInt()
            limit != null && dist != null && speed > (limit * 0.85).toInt() -> 0xFFFBBF24.toInt()
            dist != null -> 0xFF34D399.toInt()
            else -> 0xFFF4F6F8.toInt()
        }
        speedView?.text = speed.toString()
        speedView?.setTextColor(color)
        limitView?.text = "LIMIT  ${limit?.toString() ?: "—"}"
        distView?.text = "DIST  ${dist?.let { "$it m" } ?: "—"}"
    }

    companion object {
        @Volatile
        private var instance: SpeedHud? = null

        fun of(ctx: Context): SpeedHud {
            return instance ?: synchronized(this) {
                instance ?: SpeedHud(ctx.applicationContext).also { instance = it }
            }
        }
    }
}
