package vn.wiseedu.gplx_tuhoc

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Màn hình hiện nội dung lỗi khi app dừng đột ngột. */
class CrashActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val report = intent.getStringExtra(REPORT).orEmpty()
        val gap = (16 * resources.displayMetrics.density).toInt()

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            fitsSystemWindows = true
            setPadding(gap, gap, gap, gap)
        }
        column.addView(TextView(this).apply {
            text = getString(R.string.crash_message)
            textSize = 18f
        })
        column.addView(Button(this).apply {
            text = getString(R.string.crash_copy)
            setOnClickListener {
                getSystemService(ClipboardManager::class.java)
                    .setPrimaryClip(ClipData.newPlainText("GPLX", report))
            }
        })
        column.addView(Button(this).apply {
            text = getString(R.string.crash_reopen)
            setOnClickListener {
                startActivity(
                    Intent(this@CrashActivity, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                finish()
            }
        })
        column.addView(ScrollView(this).apply {
            addView(TextView(context).apply {
                text = report
                textSize = 11f
                typeface = Typeface.MONOSPACE
                setTextIsSelectable(true)
            })
        })
        setContentView(column)
    }

    companion object {
        const val REPORT = "report"
    }
}
