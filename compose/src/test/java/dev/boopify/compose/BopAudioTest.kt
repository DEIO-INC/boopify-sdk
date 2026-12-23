package dev.boopify.compose

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class BopAudioTest {
    @Test fun wavDecoderAcceptsPaddedAncillaryChunksAndStereoPcm() {
        val bytes = ByteBuffer.allocate(58).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray()); putInt(50); put("WAVE".toByteArray())
            put("JUNK".toByteArray()); putInt(1); put(42); put(0)
            put("fmt ".toByteArray()); putInt(16); putShort(1); putShort(2); putInt(44100)
            putInt(176400); putShort(4); putShort(16)
            put("data".toByteArray()); putInt(4); put(byteArrayOf(1, 2, 3, 4))
        }.array()
        val pcm = decodeBopWav(bytes)
        assertEquals(44100, pcm.rate)
        assertEquals(2, pcm.channels)
        assertArrayEquals(byteArrayOf(1, 2, 3, 4), pcm.bytes)
    }

    @Test(expected = IllegalArgumentException::class)
    fun truncatedWaveIsRejected() { decodeBopWav("RIFF0000WAVEdata9999".toByteArray()) }
}
