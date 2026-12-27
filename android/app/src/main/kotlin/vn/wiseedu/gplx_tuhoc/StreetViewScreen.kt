package vn.wiseedu.gplx_tuhoc

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Bố cục: ảnh đường, hàng nút, bản đồ, rồi vô lăng và bàn đạp.
 *
 * Không đặt gì lên ảnh và bản đồ để logo và bản quyền của Google luôn lộ rõ.
 */
@SuppressLint("ViewConstructor")
class StreetViewScreen(
    context: Context,
    roadView: View,
    mapView: View,
    actions: Actions,
) : LinearLayout(context) {
    interface Actions {
        fun onGas(pressed: Boolean)
        fun onBrake(pressed: Boolean)
        fun onExit()
        fun onPickPlace()
        fun onTurnAround()
        fun onToggleLook()
    }

    val wheel = SteeringWheelView(context)
    private val speed = text(34f, Color.WHITE, bold = true)
    private val trip = text(13f, Color.rgb(190, 198, 208))
    private val status = text(14f, Color.WHITE)
    private val lookButton = action("Nhìn quanh", actions::onToggleLook)

    init {
        orientation = VERTICAL
        setBackgroundColor(Color.rgb(28, 33, 48))
        addView(roadView, LayoutParams(MATCH_PARENT, 0, 1.5f))
        addView(
            status.apply { setPadding(dp(12), dp(8), dp(12), dp(2)) },
            LayoutParams(MATCH_PARENT, WRAP_CONTENT),
        )
        addView(
            LinearLayout(context).apply {
                setPadding(dp(6), dp(4), dp(6), dp(8))
                addAction(action("Thoát", actions::onExit), 0.8f)
                addAction(action("Địa điểm", actions::onPickPlace), 1f)
                addAction(action("Quay đầu", actions::onTurnAround), 1f)
                addAction(lookButton, 1.15f)
            },
            LayoutParams(MATCH_PARENT, WRAP_CONTENT),
        )
        addView(mapView, LayoutParams(MATCH_PARENT, 0, 1f))
        addView(cockpit(actions), LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        // Android 15 vẽ tràn viền, nên chừa chỗ cho thanh hệ thống.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(
                    WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
                )
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                WindowInsets.CONSUMED
            }
        }
    }

    private fun cockpit(actions: Actions) = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(dp(12), dp(10), dp(12), dp(10))
        addView(wheel, LayoutParams(dp(136), dp(136)))
        addView(
            LinearLayout(context).apply {
                orientation = VERTICAL
                gravity = Gravity.CENTER
                addView(speed)
                addView(text(13f, Color.rgb(190, 198, 208)).apply { text = "km/h" })
                addView(trip.apply { setPadding(0, dp(6), 0, 0) })
            },
            LayoutParams(0, WRAP_CONTENT, 1f),
        )
        for ((label, color, change) in listOf(
            Triple("Phanh", Color.rgb(214, 58, 44), actions::onBrake),
            Triple("Ga", Color.rgb(47, 163, 92), actions::onGas),
        )) {
            addView(
                PedalView(context, label, color, change),
                LayoutParams(dp(62), dp(112)).apply { marginStart = dp(8) },
            )
        }
    }

    fun showStatus(message: String) {
        if (status.text != message) status.text = message
    }

    fun showDrive(kmh: Float, metres: Float) {
        val value = "${Math.round(kmh)}"
        if (speed.text != value) speed.text = value
        val km = "%.2f km".format(java.util.Locale("vi", "VN"), metres / 1000)
        if (trip.text != km) trip.text = km
    }

    fun showLooking(on: Boolean) {
        lookButton.isSelected = on
        lookButton.text = if (on) "Thôi nhìn" else "Nhìn quanh"
        lookButton.background = actionBackground(on)
    }

    private fun LinearLayout.addAction(view: View, weight: Float) = addView(
        view,
        LayoutParams(0, dp(48), weight).apply { setMargins(dp(3), 0, dp(3), 0) },
    )

    private fun action(label: String, onClick: () -> Unit) = text(14f, Color.WHITE, bold = true).apply {
        text = label
        maxLines = 1
        isClickable = true
        isFocusable = true
        background = actionBackground(false)
        setOnClickListener { onClick() }
    }

    private fun actionBackground(on: Boolean) = GradientDrawable().apply {
        cornerRadius = dp(12).toFloat()
        setColor(if (on) Color.rgb(31, 138, 76) else Color.rgb(58, 66, 88))
    }

    private fun text(size: Float, color: Int, bold: Boolean = false) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
