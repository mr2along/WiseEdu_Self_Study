package vn.wiseedu.gplx_tuhoc

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StreetDriverTest {
    private val straight = listOf(RoadLink("truoc", 0f), RoadLink("sau", 180f))

    private fun StreetDriver.run(
        seconds: Float,
        links: List<RoadLink>,
        spacing: Float = 10f,
    ): List<String> {
        val visited = mutableListOf<String>()
        repeat((seconds * 60).toInt()) {
            update(1 / 60f, links)?.let {
                visited += it.panoId
                arrived(spacing)
            }
        }
        return visited
    }

    @Test
    fun `giu ga thi xe chay toi, khong qua toc do toi da`() {
        val driver = StreetDriver().apply { gas = true }
        val visited = driver.run(20f, straight)
        assertTrue("${visited.size}", visited.size in 14..22)
        assertTrue(visited.all { it == "truoc" })
        assertTrue(driver.speed <= StreetDriver.MAX_SPEED)
        assertTrue(driver.kmh > 30)
    }

    @Test
    fun `phanh thi dung han`() {
        val driver = StreetDriver().apply { gas = true }
        driver.run(5f, straight)
        driver.gas = false
        driver.brake = true
        driver.run(3f, straight)
        assertEquals(0f, driver.speed)
        assertFalse(driver.moving)
    }

    @Test
    fun `anh phong dan giua hai diem roi tro ve`() {
        val driver = StreetDriver().apply { gas = true }
        var last = 0f
        var next: RoadLink? = null
        while (next == null) {
            next = driver.update(1 / 60f, straight)
            assertTrue(driver.zoom >= last)
            assertTrue(driver.zoom <= 1f)
            last = driver.zoom
        }
        assertTrue("$last", last > 0.5f)
        driver.arrived(10f)
        assertEquals(0f, driver.zoom)
    }

    @Test
    fun `dang tai anh thi khong yeu cau them anh`() {
        val driver = StreetDriver().apply { gas = true }
        var next: RoadLink? = null
        while (next == null) next = driver.update(1 / 60f, straight)
        repeat(300) { assertNull(driver.update(1 / 60f, straight)) }
        driver.loadFailed()
        assertFalse(driver.moving)
        assertFalse(driver.loading)
    }

    @Test
    fun `danh lai phai o nga tu thi re phai, buong lai thi bam duong`() {
        val crossing = straight + RoadLink("phai", 90f) + RoadLink("trai", 270f)
        val driver = StreetDriver().apply {
            gas = true
            steer = 1f
        }
        driver.run(1.3f, crossing)
        driver.steer = 0f
        val visited = driver.run(5f, crossing)
        assertTrue("$visited", visited.isNotEmpty() && visited.all { it == "phai" })
        assertEquals(90f, driver.heading, 0.5f)
    }

    @Test
    fun `het duong thi dung va bao`() {
        val driver = StreetDriver().apply { gas = true }
        driver.run(2f, listOf(RoadLink("sau", 180f)))
        assertTrue(driver.blocked)
        assertFalse(driver.moving)
        driver.face(180f)
        driver.gas = true
        assertTrue(driver.run(5f, listOf(RoadLink("sau", 180f))).isNotEmpty())
    }

    @Test
    fun `goc quay ngan nhat qua huong bac`() {
        assertEquals(20f, StreetDriver.signedDifference(350f, 10f), 1e-3f)
        assertEquals(-20f, StreetDriver.signedDifference(10f, 350f), 1e-3f)
        assertTrue(abs(StreetDriver.normalize(-90f) - 270f) < 1e-3f)
    }
}
