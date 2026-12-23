package dev.boopify.compose

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BopMotionTest {
    @Test fun delayedFramesKeepTheStaticGeometryUntilTheirFirstKey() {
        val frames = listOf(BopFrame(80f, floatArrayOf(4f, 8f), null), BopFrame(180f, floatArrayOf(14f, 28f), null))
        assertNull(sampleFrames(frames, 79f))
        assertArrayEquals(floatArrayOf(4f, 8f), sampleFrames(frames, 80f), 0f)
        assertArrayEquals(floatArrayOf(9f, 18f), sampleFrames(frames, 130f), .0001f)
        assertArrayEquals(floatArrayOf(14f, 28f), sampleFrames(frames, 900f), 0f)
    }

    @Test fun easingInvertsTheXCoordinateAndUsesTheStartingFramesCurve() {
        val ease = floatArrayOf(.22f, .8f, .25f, 1f)
        // Independent double-precision solution of x(t)=0.5, then y(t).
        assertEquals(.9372f, cubicEase(.5f, ease), .0001f)
        val frames = listOf(BopFrame(0f, floatArrayOf(0f), ease), BopFrame(100f, floatArrayOf(100f), null))
        assertEquals(cubicEase(.5f, ease) * 100, sampleFrames(frames, 50f)!![0], .001f)
        assertEquals(0f, cubicEase(0f, ease), 0f)
        assertEquals(1f, cubicEase(1f, ease), 0f)
    }

    @Test fun exactInternalKeysUseTheirOwnValues() {
        val frames = listOf(BopFrame(0f, floatArrayOf(1f), null), BopFrame(50f, floatArrayOf(8f), null),
            BopFrame(100f, floatArrayOf(4f), null))
        assertArrayEquals(floatArrayOf(8f), sampleFrames(frames, 50f), 0f)
        assertArrayEquals(floatArrayOf(6f), sampleFrames(frames, 75f), .0001f)
    }

    @Test fun slugsRejectAssetTraversalAndUnsupportedNames() {
        listOf("download", "video-call", "2fa").forEach(::requireBopSlug)
        listOf("../download", "/download", "download.bop", "UP", "a--b", "", "a/b", "a-").forEach {
            try { requireBopSlug(it); throw AssertionError("Accepted unsafe slug: $it") }
            catch (_: IllegalArgumentException) { }
        }
    }
}
