package vn.wiseedu.gplx_tuhoc

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.view.Surface

/** Đổi chuyển động xoay điện thoại thành góc nhìn, tính từ lúc bật. */
class HeadTracker(context: Context, private val rotation: () -> Int) : SensorEventListener {
    private val manager = context.getSystemService(SensorManager::class.java)
    private val sensor: Sensor? = manager?.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
    private val matrix = FloatArray(9)
    private val upright = FloatArray(9)
    private val angles = FloatArray(3)
    private var baseYaw: Float? = null
    private var baseTilt = 0f

    val available get() = sensor != null
    var active = false
        private set

    /** Độ, dương là quay sang phải và ngẩng lên. */
    var yaw = 0f
        private set
    var tilt = 0f
        private set

    fun start() {
        if (active || sensor == null) return
        baseYaw = null
        active = manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    fun stop() {
        manager?.unregisterListener(this)
        active = false
        yaw = 0f
        tilt = 0f
    }

    override fun onSensorChanged(event: SensorEvent) {
        SensorManager.getRotationMatrixFromVector(matrix, event.values)
        val (x, y) = when (rotation()) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
        }
        SensorManager.remapCoordinateSystem(matrix, x, y, upright)
        // Hướng nhìn là hướng mặt lưng điện thoại.
        SensorManager.remapCoordinateSystem(
            upright,
            SensorManager.AXIS_X,
            SensorManager.AXIS_Z,
            matrix,
        )
        SensorManager.getOrientation(matrix, angles)
        val nowYaw = Math.toDegrees(angles[0].toDouble()).toFloat()
        val nowTilt = -Math.toDegrees(angles[1].toDouble()).toFloat()
        val base = baseYaw
        if (base == null) {
            baseYaw = nowYaw
            baseTilt = nowTilt
            return
        }
        yaw = StreetDriver.signedDifference(base, nowYaw)
        tilt = (nowTilt - baseTilt).coerceIn(-60f, 60f)
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit
}
