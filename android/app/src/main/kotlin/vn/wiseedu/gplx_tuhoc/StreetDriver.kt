package vn.wiseedu.gplx_tuhoc

import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min

/** Một ảnh kề có thể đi tới, [bearing] là hướng la bàn. */
data class RoadLink(val panoId: String, val bearing: Float)

/**
 * Lái xe trên chuỗi ảnh Street View.
 *
 * Ảnh chụp cách nhau khoảng 10 m, nên giữa hai ảnh màn hình phóng dần vào
 * giữa để có cảm giác xe tiến tới, rồi mới chuyển sang ảnh kế tiếp.
 */
class StreetDriver {
    /** Mét trên giây. */
    var speed = 0f
        private set

    /** Hướng xe chạy, độ la bàn từ 0 đến 360. */
    var heading = 0f
        private set

    /** Quãng đã đi kể từ ảnh đang xem. */
    var progress = 0f
        private set

    /** Tổng quãng đường, mét. */
    var distance = 0f
        private set
    var gas = false
    var brake = false

    /** Từ -1 (hết lái trái) đến 1 (hết lái phải). */
    var steer = 0f
        set(value) {
            field = value.coerceIn(-1f, 1f)
        }

    /** Đang chờ tải ảnh kế tiếp. */
    var loading = false
        private set

    /** Vừa tới chỗ không còn ảnh theo hướng đang đi. */
    var blocked = false
        private set

    private var stepLength = DEFAULT_STEP

    val kmh get() = speed * 3.6f
    val moving get() = speed > 0.05f

    /** Độ phóng của khung nhìn, theo thang của Google: thêm 1 là gấp đôi. */
    val zoom: Float
        get() {
            val travelled = min(progress, stepLength)
            return (ln(FOCUS / (FOCUS - travelled)) / ln(2f)).coerceIn(0f, MAX_ZOOM)
        }

    fun face(bearing: Float) {
        heading = normalize(bearing)
        blocked = false
    }

    fun stop() {
        speed = 0f
        gas = false
        brake = false
    }

    /** Trả về ảnh cần chuyển tới, hoặc null nếu vẫn ở ảnh hiện tại. */
    fun update(dt: Float, links: List<RoadLink>): RoadLink? {
        val change = when {
            brake -> -BRAKING
            gas -> ACCELERATION * (1 - speed / MAX_SPEED)
            else -> -COASTING
        }
        speed = max(0f, speed + change * dt)

        if (abs(steer) > STEER_DEAD_ZONE) {
            face(heading + steer * TURN_RATE * dt)
        } else if (moving) {
            // Buông lái thì xe tự bám theo tim đường.
            nearest(links, heading, LANE_ANGLE)?.let {
                val off = signedDifference(heading, it.bearing)
                heading = normalize(heading + off.coerceIn(-ALIGN_RATE * dt, ALIGN_RATE * dt))
            }
        }
        if (loading || !moving) return null

        val next = nearest(links, heading + steer * STEER_LOOKAHEAD, MAX_TURN)
        if (next == null) {
            blocked = true
            stop()
            return null
        }
        blocked = false
        val step = speed * dt
        progress += step
        distance += step
        if (progress < stepLength) return null
        loading = true
        return next
    }

    /** Ảnh mới đã hiện. [moved] là khoảng cách thật tới ảnh trước, mét. */
    fun arrived(moved: Float) {
        if (loading && moved in MIN_STEP..MAX_STEP) stepLength = moved
        loading = false
        progress = 0f
    }

    /** Không tải được ảnh kế tiếp. */
    fun loadFailed() {
        loading = false
        progress = 0f
        stop()
    }

    companion object {
        const val MAX_SPEED = 40 / 3.6f
        const val DEFAULT_STEP = 10f
        private const val ACCELERATION = 2.8f
        private const val BRAKING = 6f
        private const val COASTING = 0.7f
        private const val TURN_RATE = 55f
        private const val ALIGN_RATE = 50f
        private const val STEER_DEAD_ZONE = 0.06f
        private const val STEER_LOOKAHEAD = 30f
        private const val LANE_ANGLE = 45f
        private const val MAX_TURN = 70f
        private const val MIN_STEP = 3f
        private const val MAX_STEP = 25f

        /** Khoảng cách tới cảnh vật mà độ phóng khớp nhất. */
        private const val FOCUS = 24f
        private const val MAX_ZOOM = 1f

        fun normalize(degrees: Float) = ((degrees % 360) + 360) % 360

        /** Góc quay ngắn nhất từ [from] sang [to], từ -180 đến 180. */
        fun signedDifference(from: Float, to: Float) = normalize(to - from + 180) - 180

        fun nearest(links: List<RoadLink>, bearing: Float, limit: Float) = links
            .minByOrNull { abs(signedDifference(bearing, it.bearing)) }
            ?.takeIf { abs(signedDifference(bearing, it.bearing)) <= limit }
    }
}
