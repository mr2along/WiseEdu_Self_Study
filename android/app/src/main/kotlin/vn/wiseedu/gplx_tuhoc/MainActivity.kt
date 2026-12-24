package vn.wiseedu.gplx_tuhoc

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
