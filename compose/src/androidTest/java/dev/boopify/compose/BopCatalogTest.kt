package dev.boopify.compose

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlinx.coroutines.runBlocking

/** Run against the release-staged assets, with no network or external service. */
@RunWith(AndroidJUnit4::class)
class BopCatalogTest {
    @Test fun bundledCatalogRendersAllStylesThemesAndStates() {
        val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
        val slugs = assets.list("boopify")!!.filter { it.endsWith(".bop") }.map { it.removeSuffix(".bop") }
        assertTrue("Stage the 100 .bop release files under src/main/assets/boopify", slugs.size == 100)
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        var renders = 0
        try {
            slugs.forEach { slug ->
                val data = BopAssets.load(assets, slug)
                assertEquals(slug, data.slug)
                BopStyle.entries.forEach { style ->
                    val variant = data.styles.getValue(style.key)
                    listOf(false, true).forEach { dark ->
                        val renderer = BopRenderer(if (dark) 0xfff6f6f8.toInt() else 0xff202023.toInt(), Color.BLUE, .2f)
                        BopState.entries.forEach { state ->
                            bitmap.eraseColor(Color.TRANSPARENT)
                            renderer.draw(canvas, 96f, 96f, variant, state, dark,
                                if (state == BopState.Action) variant.duration * .38f else null, 120f, true)
                            val pixels = IntArray(96 * 96)
                            bitmap.getPixels(pixels, 0, 96, 0, 0, 96, 96)
                            assertTrue("Empty artwork: $slug/${style.key}/$dark/$state", pixels.count { Color.alpha(it) > 16 } > 12)
                            renders++
                        }
                    }
                }
            }
            assertEquals(slugs.size * 9 * 10, renders)
        } finally { bitmap.recycle() }
    }

    @Test fun maskCutsAndTonalReplacementPreserveTransparentGaps() {
        val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
        val data = BopAssets.load(assets, "download")
        val bitmap = Bitmap.createBitmap(240, 240, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        try {
            val renderer = BopRenderer(Color.RED, Color.BLUE, .2f)
            renderer.draw(canvas, 240f, 240f, data.styles.getValue("tonal"), BopState.Idle, false, null, 0f, false)
            val pixels = IntArray(240 * 240)
            bitmap.getPixels(pixels, 0, 240, 0, 0, 240, 240)
            assertTrue("Tonal mask must contain half opacity", pixels.any { Color.alpha(it) in 130..135 })
            assertTrue("Tonal edges must retain full ink", pixels.any { Color.alpha(it) == 255 && Color.red(it) == 255 })
            assertEquals("Mask must not flood the surrounding canvas", 0, bitmap.getPixel(0, 0))
        } finally { bitmap.recycle() }
    }

    @Test fun bundledSoundsDecodeAsPcm() {
        val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
        listOf("result-success.wav", "result-error.wav").forEach { file ->
            val pcm = decodeBopWav(assets.open("boopify/$file").use { it.readBytes() })
            assertTrue(pcm.bytes.isNotEmpty())
        }
    }

    @Test fun actionAndResultSoundsInitializeWriteAndComplete() = runBlocking {
        val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
        val data = BopAssets.load(assets, "download")
        listOf(BopState.Action, BopState.Success, BopState.Error).forEach { state ->
            playBopSound(assets, data, state, .001f)
        }
    }
}
