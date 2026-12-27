package vn.wiseedu.gplx_tuhoc

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/** Vô lăng kéo bằng ngón tay, tự trả về giữa khi thả. */
class SteeringWheelView(context: Context) : View(context) {
    /** Từ -1 đến 1, dương là sang phải. */
    var steer = 0f
        private set
    private var held = false
    private var lastAngle = 0f
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val arc = RectF()

    init {
        contentDescription = "Vô lăng"
    }

    /** Gọi mỗi khung hình. */
    fun relax(dt: Float) {
        if (held || steer == 0f) return
        val back = RETURN_RATE * dt
        steer = if (kotlin.math.abs(steer) <= back) 0f else steer - back * kotlin.math.sign(steer)
        invalidate()
    }

    private fun angle(event: MotionEvent) =
        atan2(event.y - height / 2f, event.x - width / 2f)

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                held = true
                lastAngle = angle(event)
            }
            MotionEvent.ACTION_MOVE -> {
                val now = angle(event)
                val delta = atan2(sin(now - lastAngle), cos(now - lastAngle))
                lastAngle = now
                steer = (steer + delta / MAX_TURN).coerceIn(-1f, 1f)
                invalidate()
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> held = false
        }
        return true
    }

    override fun onDraw(canvas: Canvas) {
        val r = min(width, height) / 2f
        val rim = r * 0.17f
        canvas.translate(width / 2f, height / 2f)
        canvas.rotate(Math.toDegrees((steer * MAX_TURN).toDouble()).toFloat())
        paint.style = Paint.Style.STROKE
        paint.color = Color.rgb(74, 81, 90)
        paint.strokeWidth = r * 0.2f
        for (a in floatArrayOf(0f, PI.toFloat(), PI.toFloat() / 2)) {
            canvas.drawLine(0f, 0f, cos(a) * (r - rim), sin(a) * (r - rim), paint)
        }
        paint.color = Color.rgb(92, 100, 110)
        paint.strokeWidth = rim
        canvas.drawCircle(0f, 0f, r - rim / 2 - 2, paint)
        // Vạch vàng ở đỉnh cho biết vô lăng đã quay bao nhiêu.
        paint.color = Color.rgb(242, 194, 48)
        val edge = r - rim / 2 - 2
        arc.set(-edge, -edge, edge, edge)
        canvas.drawArc(arc, -97f, 14f, false, paint)
        paint.style = Paint.Style.FILL
        paint.color = Color.rgb(74, 81, 90)
        canvas.drawCircle(0f, 0f, r * 0.3f, paint)
    }

    private companion object {
        const val MAX_TURN = (PI * 0.75).toFloat()
        const val RETURN_RATE = 2.2f
    }
}

/** Bàn đạp ga hoặc phanh, có tác dụng khi đang giữ. */
class PedalView(
    context: Context,
    private val label: String,
    private val color: Int,
    private val onPressedChange: (Boolean) -> Unit,
) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
    }
    private val rect = RectF()
    private val density = resources.displayMetrics.density

    init {
        contentDescription = label
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> isPressed = true
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> isPressed = false
        }
        return true
    }

    override fun dispatchSetPressed(pressed: Boolean) {
        onPressedChange(pressed)
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val inset = 2 * density
        rect.set(inset, inset, width - inset, height - inset)
        paint.style = Paint.Style.FILL
        paint.color = if (isPressed) color else Color.rgb(27, 30, 34)
        canvas.drawRoundRect(rect, 14 * density, 14 * density, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2 * density
        paint.color = color
        canvas.drawRoundRect(rect, 14 * density, 14 * density, paint)
        paint.style = Paint.Style.FILL
        paint.color = Color.WHITE
        paint.textSize = 15 * density * resources.configuration.fontScale.coerceAtMost(1.3f)
        canvas.drawText(label, width / 2f, height - 16 * density, paint)
    }
}
