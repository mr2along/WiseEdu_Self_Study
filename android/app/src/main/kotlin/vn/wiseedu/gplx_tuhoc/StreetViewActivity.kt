package vn.wiseedu.gplx_tuhoc

import android.app.Activity
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.google.android.gms.maps.CameraUpdateFactory
import com.google.android.gms.maps.GoogleMap
import com.google.android.gms.maps.MapView
import com.google.android.gms.maps.StreetViewPanorama
import com.google.android.gms.maps.StreetViewPanoramaOptions
import com.google.android.gms.maps.StreetViewPanoramaView
import com.google.android.gms.maps.model.BitmapDescriptorFactory
import com.google.android.gms.maps.model.LatLng
import com.google.android.gms.maps.model.Marker
import com.google.android.gms.maps.model.MarkerOptions
import com.google.android.gms.maps.model.StreetViewPanoramaCamera
import com.google.android.gms.maps.model.StreetViewSource
import kotlin.math.abs

/**
 * Đi dọc đường thật bằng Street View: ảnh ở trên, bản đồ Google ở dưới.
 *
 * Google tính phí mỗi lần tạo khung Street View, nên cả màn hình chỉ dùng một
 * khung. Nút điều khiển nằm giữa hai phần để không che logo Google, và không
 * lưu ảnh vì điều khoản cấm.
 */
class StreetViewActivity : Activity() {
    private lateinit var streetView: StreetViewPanoramaView
    private lateinit var mapView: MapView
    private lateinit var status: TextView
    private lateinit var goButton: Button
    private val handler = Handler(Looper.getMainLooper())
    private var panorama: StreetViewPanorama? = null
    private var map: GoogleMap? = null
    private var marker: Marker? = null
    private var position = DEFAULT_POSITION
    private var going = false
    private val advance = Runnable { goForward() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val saved = getPreferences(MODE_PRIVATE)
        position = LatLng(
            Double.fromBits(saved.getLong(KEY_LAT, DEFAULT_POSITION.latitude.toBits())),
            Double.fromBits(saved.getLong(KEY_LNG, DEFAULT_POSITION.longitude.toBits())),
        )
        buildLayout()
        streetView.onCreate(savedInstanceState?.getBundle(KEY_PANORAMA))
        mapView.onCreate(savedInstanceState?.getBundle(KEY_MAP))
        streetView.getStreetViewPanoramaAsync(::onPanoramaReady)
        mapView.getMapAsync(::onMapReady)
    }

    private fun buildLayout() {
        streetView = StreetViewPanoramaView(
            this,
            StreetViewPanoramaOptions().position(position, SEARCH_RADIUS, StreetViewSource.OUTDOOR),
        )
        mapView = MapView(this)
        status = TextView(this).apply {
            text = "Đang tải ảnh đường..."
            setTextColor(Color.WHITE)
            textSize = 14f
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(8), dp(12), 0)
        }
        goButton = button("Đi") { setGoing(!going) }
        val controls = LinearLayout(this).apply {
            setPadding(dp(6), dp(2), dp(6), dp(6))
            addView(button("Thoát") { finish() }, weighted(1f))
            addView(button("◀ Trái") { turn(-TURN_STEP) }, weighted(1f))
            addView(goButton, weighted(1.2f))
            addView(button("Phải ▶") { turn(TURN_STEP) }, weighted(1f))
        }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(28, 33, 48))
            addView(streetView, stretched(1.2f))
            addView(status, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            addView(controls, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            addView(mapView, stretched(1f))
        }
        // Android 15 vẽ tràn viền, nên chừa chỗ cho thanh hệ thống.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            root.setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(
                    WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
                )
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                WindowInsets.CONSUMED
            }
        }
        setContentView(root)
    }

    private fun button(label: String, action: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        setOnClickListener { action() }
    }

    private fun weighted(weight: Float) =
        LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, weight)

    private fun stretched(weight: Float) =
        LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, weight)

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun onPanoramaReady(view: StreetViewPanorama) {
        panorama = view
        view.isStreetNamesEnabled = true
        view.setOnStreetViewPanoramaChangeListener { location ->
            handler.removeCallbacks(advance)
            if (location == null) {
                setGoing(false)
                status.text = "Chỗ này chưa có ảnh. Chạm vào con đường khác trên bản đồ."
                return@setOnStreetViewPanoramaChangeListener
            }
            position = location.position
            showOnMap()
            status.text = "Bấm Đi để chạy, Trái hoặc Phải để đổi hướng."
            if (going) handler.postDelayed(advance, STEP_MILLIS)
        }
        view.setOnStreetViewPanoramaCameraChangeListener { camera ->
            marker?.rotation = camera.bearing
        }
    }

    private fun onMapReady(googleMap: GoogleMap) {
        map = googleMap
        googleMap.moveCamera(CameraUpdateFactory.newLatLngZoom(position, 16.5f))
        googleMap.setOnMapClickListener { point ->
            setGoing(false)
            status.text = "Đang tải ảnh đường..."
            panorama?.setPosition(point, SEARCH_RADIUS, StreetViewSource.OUTDOOR)
        }
        showOnMap()
    }

    private fun showOnMap() {
        val googleMap = map ?: return
        val current = marker
        if (current == null) {
            marker = googleMap.addMarker(
                MarkerOptions()
                    .position(position)
                    .flat(true)
                    .anchor(0.5f, 0.5f)
                    .icon(BitmapDescriptorFactory.fromResource(R.drawable.ic_heading)),
            )
        } else {
            current.position = position
        }
        googleMap.animateCamera(CameraUpdateFactory.newLatLng(position))
    }

    private fun setGoing(value: Boolean) {
        going = value
        goButton.text = if (value) "Dừng" else "Đi"
        handler.removeCallbacks(advance)
        if (value) goForward()
    }

    /** Sang ảnh kế tiếp gần hướng nhìn nhất. */
    private fun goForward() {
        val view = panorama ?: return setGoing(false)
        val bearing = view.panoramaCamera.bearing
        val next = view.location?.links
            ?.minByOrNull { difference(it.bearing, bearing) }
            ?.takeIf { difference(it.bearing, bearing) < MAX_TURN }
        if (next == null) {
            setGoing(false)
            status.text = "Hết đường phía trước. Bấm Trái hoặc Phải để đổi hướng."
            return
        }
        look(next.bearing)
        view.setPosition(next.panoId)
    }

    private fun turn(degrees: Float) {
        val view = panorama ?: return
        look((view.panoramaCamera.bearing + degrees + 360) % 360)
    }

    private fun look(bearing: Float) {
        panorama?.animateTo(
            StreetViewPanoramaCamera.Builder().bearing(bearing).tilt(0f).zoom(0f).build(),
            TURN_MILLIS,
        )
    }

    private fun difference(a: Float, b: Float): Float {
        val d = abs(a - b) % 360
        return if (d > 180) 360 - d else d
    }

    override fun onStart() {
        super.onStart()
        streetView.onStart()
        mapView.onStart()
    }

    override fun onResume() {
        super.onResume()
        streetView.onResume()
        mapView.onResume()
    }

    override fun onPause() {
        setGoing(false)
        getPreferences(MODE_PRIVATE).edit()
            .putLong(KEY_LAT, position.latitude.toBits())
            .putLong(KEY_LNG, position.longitude.toBits())
            .apply()
        mapView.onPause()
        streetView.onPause()
        super.onPause()
    }

    override fun onStop() {
        mapView.onStop()
        streetView.onStop()
        super.onStop()
    }

    override fun onDestroy() {
        handler.removeCallbacks(advance)
        mapView.onDestroy()
        streetView.onDestroy()
        super.onDestroy()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBundle(KEY_PANORAMA, Bundle().also(streetView::onSaveInstanceState))
        outState.putBundle(KEY_MAP, Bundle().also(mapView::onSaveInstanceState))
    }

    @Deprecated("Deprecated in Java")
    override fun onLowMemory() {
        super.onLowMemory()
        streetView.onLowMemory()
        mapView.onLowMemory()
    }

    private companion object {
        /** Trước chợ Bến Thành, TP.HCM. */
        val DEFAULT_POSITION = LatLng(10.7721, 106.6983)
        const val SEARCH_RADIUS = 60
        const val STEP_MILLIS = 1400L
        const val TURN_MILLIS = 400L
        const val TURN_STEP = 45f
        const val MAX_TURN = 60f
        const val KEY_LAT = "street_view_lat"
        const val KEY_LNG = "street_view_lng"
        const val KEY_PANORAMA = "panorama"
        const val KEY_MAP = "map"
    }
}
