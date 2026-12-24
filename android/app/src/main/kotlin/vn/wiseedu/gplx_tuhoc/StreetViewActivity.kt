package vn.wiseedu.gplx_tuhoc

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Color
import android.location.Geocoder
import android.location.Location
import android.os.Bundle
import android.text.InputType
import android.view.Choreographer
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import com.google.android.gms.maps.CameraUpdateFactory
import com.google.android.gms.maps.GoogleMap
import com.google.android.gms.maps.MapView
import com.google.android.gms.maps.StreetViewPanorama
import com.google.android.gms.maps.StreetViewPanoramaOptions
import com.google.android.gms.maps.StreetViewPanoramaView
import com.google.android.gms.maps.model.BitmapDescriptorFactory
import com.google.android.gms.maps.model.CameraPosition
import com.google.android.gms.maps.model.LatLng
import com.google.android.gms.maps.model.Marker
import com.google.android.gms.maps.model.MarkerOptions
import com.google.android.gms.maps.model.Polyline
import com.google.android.gms.maps.model.PolylineOptions
import com.google.android.gms.maps.model.StreetViewPanoramaCamera
import com.google.android.gms.maps.model.StreetViewPanoramaLocation
import com.google.android.gms.maps.model.StreetViewSource
import java.io.IOException
import java.util.Locale
import kotlin.concurrent.thread
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * Lái dọc đường thật bằng Street View, bản đồ Google bám theo xe.
 *
 * Google tính phí mỗi lần tạo khung Street View, nên cả màn hình chỉ dùng một
 * khung. Không tải trước hay lưu ảnh vì điều khoản cấm.
 */
class StreetViewActivity : Activity(), StreetViewScreen.Actions, Choreographer.FrameCallback {
    private lateinit var roadView: StreetViewPanoramaView
    private lateinit var mapView: MapView
    private lateinit var screen: StreetViewScreen
    private lateinit var head: HeadTracker
    private val driver = StreetDriver()
    private var panorama: StreetViewPanorama? = null
    private var map: GoogleMap? = null
    private var marker: Marker? = null
    private var trail: Polyline? = null
    private val visited = mutableListOf<LatLng>()
    private var position = PLACES.first().second
    private var links = emptyList<RoadLink>()

    /** Vừa chuyển tới nơi khác, chưa phải do xe chạy tới. */
    private var relocating = true
    private var loadingSince = 0L
    private var lastFrame = 0L
    private var frames = 0
    private var followMap = true

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val saved = getPreferences(MODE_PRIVATE)
        if (saved.contains(KEY_LAT)) {
            position = LatLng(
                Double.fromBits(saved.getLong(KEY_LAT, 0)),
                Double.fromBits(saved.getLong(KEY_LNG, 0)),
            )
        }
        head = HeadTracker(this) { windowManager.defaultDisplay.rotation }
        roadView = StreetViewPanoramaView(
            this,
            StreetViewPanoramaOptions().position(position, SEARCH_RADIUS, StreetViewSource.OUTDOOR),
        )
        mapView = MapView(this)
        screen = StreetViewScreen(this, roadView, mapView, this)
        setContentView(screen)
        screen.showStatus(LOADING)
        screen.showDrive(0f, 0f)
        roadView.onCreate(savedInstanceState?.getBundle(KEY_PANORAMA))
        mapView.onCreate(savedInstanceState?.getBundle(KEY_MAP))
        roadView.getStreetViewPanoramaAsync(::onPanoramaReady)
        mapView.getMapAsync(::onMapReady)
    }

    private fun onPanoramaReady(view: StreetViewPanorama) {
        panorama = view
        view.isStreetNamesEnabled = true
        view.isZoomGesturesEnabled = false
        view.setOnStreetViewPanoramaChangeListener(::onPanoramaChanged)
        // Khung có thể đã có ảnh trước khi bộ lắng nghe được gắn.
        val current: StreetViewPanoramaLocation? = view.location
        if (current != null) onPanoramaChanged(current)
    }

    private fun onPanoramaChanged(location: StreetViewPanoramaLocation?) {
        if (location == null) {
            driver.loadFailed()
            links = emptyList()
            screen.showStatus("Chỗ này chưa có ảnh. Chạm vào con đường khác trên bản đồ.")
            return
        }
        val moved = FloatArray(1)
        Location.distanceBetween(
            position.latitude,
            position.longitude,
            location.position.latitude,
            location.position.longitude,
            moved,
        )
        position = location.position
        links = location.links.map { RoadLink(it.panoId, it.bearing) }
        if (relocating) {
            relocating = false
            visited.clear()
            followMap = true
            // Quay đầu xe theo hướng đường có sẵn.
            links.firstOrNull()?.let { driver.face(it.bearing) }
        }
        driver.arrived(moved[0])
        applyCamera()
        visited += position
        if (visited.size > MAX_TRAIL) visited.removeAt(0)
        trail?.points = visited
        updateMap()
        screen.showStatus(READY)
    }

    private fun onMapReady(googleMap: GoogleMap) {
        map = googleMap
        googleMap.uiSettings.isMapToolbarEnabled = false
        googleMap.uiSettings.isTiltGesturesEnabled = false
        marker = googleMap.addMarker(
            MarkerOptions()
                .position(position)
                .flat(true)
                .anchor(0.5f, 0.5f)
                .zIndex(1f)
                .icon(BitmapDescriptorFactory.fromResource(R.drawable.ic_heading)),
        )
        trail = googleMap.addPolyline(
            PolylineOptions().addAll(visited).width(10f).color(Color.rgb(61, 123, 232)),
        )
        googleMap.setOnMapClickListener(::goTo)
        googleMap.setOnCameraMoveStartedListener { reason ->
            // Người dùng đang tự kéo bản đồ thì thôi bám theo xe.
            if (reason == GoogleMap.OnCameraMoveStartedListener.REASON_GESTURE) followMap = false
        }
        updateMap()
    }

    private fun goTo(place: LatLng) {
        driver.stop()
        relocating = true
        screen.showStatus(LOADING)
        panorama?.setPosition(place, SEARCH_RADIUS, StreetViewSource.OUTDOOR)
    }

    override fun doFrame(now: Long) {
        Choreographer.getInstance().postFrameCallback(this)
        val dt = if (lastFrame == 0L) 0f else min(0.1f, (now - lastFrame) / 1e9f)
        lastFrame = now
        screen.wheel.relax(dt)
        driver.steer = screen.wheel.steer
        val wasMoving = driver.moving
        val wasBlocked = driver.blocked
        val next = if (relocating) null else driver.update(dt, links)
        if (next != null) {
            loadingSince = now
            panorama?.setPosition(next.panoId)
        }
        if (driver.loading && now - loadingSince > LOAD_TIMEOUT_NANOS) {
            driver.loadFailed()
            screen.showStatus("Mạng chậm, chưa tải được ảnh kế tiếp. Giữ Ga để thử lại.")
        }
        if (driver.blocked && !wasBlocked) {
            screen.showStatus("Hết đường phía này. Đánh lái sang hướng khác hoặc bấm Quay đầu.")
        }
        // Đứng yên thì để người dùng tự vuốt ảnh để nhìn.
        if (driver.moving || wasMoving || driver.steer != 0f || head.active) applyCamera()
        val canPan = !driver.moving && !head.active
        panorama?.let { if (it.isPanningGesturesEnabled != canPan) it.isPanningGesturesEnabled = canPan }
        if (frames++ % 3 == 0) {
            screen.showDrive(driver.kmh, driver.distance)
            if (driver.moving || driver.steer != 0f) updateMap()
        }
    }

    private fun applyCamera() {
        panorama?.animateTo(
            StreetViewPanoramaCamera.Builder()
                .bearing(StreetDriver.normalize(driver.heading + head.yaw))
                .tilt(head.tilt)
                .zoom(driver.zoom)
                .build(),
            0,
        )
    }

    private fun updateMap() {
        val googleMap = map ?: return
        // Ước lượng vị trí giữa hai ảnh để xe trượt đều trên bản đồ.
        val angle = Math.toRadians(driver.heading.toDouble())
        val metres = min(driver.progress, StreetDriver.DEFAULT_STEP).toDouble()
        val here = LatLng(
            position.latitude + metres * cos(angle) / METRES_PER_DEGREE,
            position.longitude + metres * sin(angle) /
                (METRES_PER_DEGREE * cos(Math.toRadians(position.latitude))),
        )
        marker?.position = here
        marker?.rotation = driver.heading
        if (!followMap) return
        googleMap.moveCamera(
            CameraUpdateFactory.newCameraPosition(
                CameraPosition.Builder()
                    .target(here)
                    .zoom(MAP_ZOOM)
                    .bearing(driver.heading)
                    .tilt(MAP_TILT)
                    .build(),
            ),
        )
    }

    override fun onGas(pressed: Boolean) {
        if (pressed && !driver.moving) {
            followMap = true
            // Đang đứng yên thì đi về phía người dùng đang nhìn.
            val view = panorama
            if (view != null && !head.active) driver.face(view.panoramaCamera.bearing)
        }
        driver.gas = pressed
    }

    override fun onBrake(pressed: Boolean) {
        driver.brake = pressed
    }

    override fun onExit() = finish()

    override fun onTurnAround() {
        driver.stop()
        driver.face(driver.heading + 180)
        applyCamera()
        updateMap()
        screen.showStatus(READY)
    }

    override fun onToggleLook() {
        if (head.active) {
            head.stop()
            applyCamera()
        } else if (head.available) {
            head.start()
            screen.showStatus("Xoay điện thoại để nhìn sang hai bên.")
        } else {
            screen.showStatus("Máy này không có cảm biến xoay. Hãy vuốt ảnh để nhìn.")
        }
        screen.showLooking(head.active)
    }

    override fun onPickPlace() {
        driver.stop()
        val names = PLACES.map { it.first } + "Tìm địa chỉ khác..."
        AlertDialog.Builder(this)
            .setTitle("Bắt đầu lái từ đâu?")
            .setItems(names.toTypedArray()) { _, index ->
                PLACES.getOrNull(index)?.let { goTo(it.second) } ?: askAddress()
            }
            .setNegativeButton("Hủy", null)
            .show()
    }

    private fun askAddress() {
        val input = EditText(this).apply {
            hint = "Ví dụ: 30/4, Ninh Kiều, Cần Thơ"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_WORDS
            imeOptions = EditorInfo.IME_ACTION_SEARCH
        }
        val margin = (20 * resources.displayMetrics.density).toInt()
        val frame = FrameLayout(this).apply {
            setPadding(margin, 0, margin, 0)
            addView(input)
        }
        AlertDialog.Builder(this)
            .setTitle("Tìm địa chỉ")
            .setView(frame)
            .setPositiveButton("Tìm") { _, _ -> search(input.text.toString().trim()) }
            .setNegativeButton("Hủy", null)
            .show()
    }

    @Suppress("DEPRECATION")
    private fun search(query: String) {
        if (query.isEmpty()) return
        screen.showStatus("Đang tìm $query...")
        thread {
            val found = try {
                Geocoder(applicationContext, Locale("vi", "VN"))
                    .getFromLocationName("$query, Việt Nam", 1)
                    ?.firstOrNull()
            } catch (_: IOException) {
                null
            }
            runOnUiThread {
                if (isDestroyed) return@runOnUiThread
                if (found == null) {
                    screen.showStatus("Không tìm thấy $query. Thử ghi thêm quận hoặc tỉnh.")
                } else {
                    goTo(LatLng(found.latitude, found.longitude))
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        roadView.onStart()
        mapView.onStart()
    }

    override fun onResume() {
        super.onResume()
        roadView.onResume()
        mapView.onResume()
        lastFrame = 0
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun onPause() {
        Choreographer.getInstance().removeFrameCallback(this)
        driver.stop()
        head.stop()
        screen.showLooking(false)
        getPreferences(MODE_PRIVATE).edit()
            .putLong(KEY_LAT, position.latitude.toBits())
            .putLong(KEY_LNG, position.longitude.toBits())
            .apply()
        mapView.onPause()
        roadView.onPause()
        super.onPause()
    }

    override fun onStop() {
        mapView.onStop()
        roadView.onStop()
        super.onStop()
    }

    override fun onDestroy() {
        mapView.onDestroy()
        roadView.onDestroy()
        super.onDestroy()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBundle(KEY_PANORAMA, Bundle().also(roadView::onSaveInstanceState))
        outState.putBundle(KEY_MAP, Bundle().also(mapView::onSaveInstanceState))
    }

    @Deprecated("Deprecated in Java")
    override fun onLowMemory() {
        super.onLowMemory()
        roadView.onLowMemory()
        mapView.onLowMemory()
    }

    private companion object {
        val PLACES = listOf(
            "Chợ Bến Thành, TP.HCM" to LatLng(10.7721, 106.6983),
            "Hồ Gươm, Hà Nội" to LatLng(21.0313, 105.8516),
            "Cầu Rồng, Đà Nẵng" to LatLng(16.0611, 108.2235),
            "Bến Ninh Kiều, Cần Thơ" to LatLng(10.0325, 105.7885),
        )
        const val LOADING = "Đang tải ảnh đường..."
        const val READY = "Giữ Ga để chạy, xoay vô lăng để rẽ ở ngã tư."
        const val SEARCH_RADIUS = 60
        const val LOAD_TIMEOUT_NANOS = 8_000_000_000L
        const val MAX_TRAIL = 500
        const val MAP_ZOOM = 17.5f
        const val MAP_TILT = 45f
        const val METRES_PER_DEGREE = 111_320.0
        const val KEY_LAT = "street_view_lat"
        const val KEY_LNG = "street_view_lng"
        const val KEY_PANORAMA = "panorama"
        const val KEY_MAP = "map"
    }
}
