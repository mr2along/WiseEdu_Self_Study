package vn.wiseedu.gplx_tuhoc

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Dùng chung engine với dịch vụ nghe nền, để đọc tiếp khi màn hình tắt.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gplx/street_view")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(BuildConfig.HAS_MAPS_KEY)
                    "open" -> {
                        startActivity(Intent(this, StreetViewActivity::class.java))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
