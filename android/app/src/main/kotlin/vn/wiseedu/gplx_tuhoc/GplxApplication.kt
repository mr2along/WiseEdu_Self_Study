package vn.wiseedu.gplx_tuhoc

import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Process
import java.io.File
import kotlin.system.exitProcess

/**
 * Khi app hỏng thì mở [CrashActivity] để người dùng đọc và gửi lại nội dung lỗi.
 *
 * Gắn ở [attachBaseContext] vì các thư viện tự khởi động (quảng cáo,
 * WorkManager) chạy trước [onCreate].
 */
class GplxApplication : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        if (!inCrashProcess()) {
            Thread.setDefaultUncaughtExceptionHandler { _, error -> show(error) }
        }
    }

    private fun show(error: Throwable) {
        android.util.Log.e("Gplx", "App dừng đột ngột", error)
        try {
            val report = "WiseEdu GPLX ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})\n" +
                "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}\n\n" +
                error.stackTraceToString().take(REPORT_LIMIT)
            startActivity(
                Intent(this, CrashActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                    .putExtra(CrashActivity.REPORT, report),
            )
        } finally {
            Process.killProcess(Process.myPid())
            exitProcess(10)
        }
    }

    /** Màn hình báo lỗi chạy ở tiến trình riêng, nên vẫn mở được khi tiến trình chính hỏng. */
    private fun inCrashProcess() =
        File("/proc/self/cmdline").readText().trim('\u0000').endsWith(":crash")

    private companion object {
        const val REPORT_LIMIT = 12_000
    }
}
