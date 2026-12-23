package dev.boopify.compose

import android.content.res.AssetManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal data class BopPcm(val rate: Int, val channels: Int, val bytes: ByteArray)

/** Walk chunks rather than assuming that PCM starts at byte 44. */
internal fun decodeBopWav(bytes: ByteArray): BopPcm {
    require(bytes.size >= 12 && String(bytes, 0, 4, Charsets.US_ASCII) == "RIFF" &&
        String(bytes, 8, 4, Charsets.US_ASCII) == "WAVE") { "Invalid Boopify WAV" }
    val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    var rate = 0
    var channels = 0
    var samples: ByteArray? = null
    var offset = 12
    while (offset <= bytes.size - 8) {
        val length = buffer.getInt(offset + 4)
        require(length >= 0 && length <= bytes.size - offset - 8) { "Truncated Boopify WAV chunk" }
        when (String(bytes, offset, 4, Charsets.US_ASCII)) {
            "fmt " -> {
                require(length >= 16 && buffer.getShort(offset + 8).toInt() == 1 &&
                    buffer.getShort(offset + 22).toInt() == 16) { "Boopify requires 16-bit PCM WAV" }
                channels = buffer.getShort(offset + 10).toInt()
                rate = buffer.getInt(offset + 12)
            }
            "data" -> samples = bytes.copyOfRange(offset + 8, offset + 8 + length)
        }
        val next = offset.toLong() + 8L + length + (length and 1)
        if (next > bytes.size) break
        offset = next.toInt()
    }
    val pcm = requireNotNull(samples) { "Boopify WAV has no samples" }
    require(channels in 1..2 && rate in 8000..192000 && pcm.isNotEmpty() && pcm.size % (channels * 2) == 0) {
        "Invalid Boopify PCM format"
    }
    return BopPcm(rate, channels, pcm)
}

internal suspend fun playBopSound(assets: AssetManager, data: BopData, state: BopState, volume: Float) {
    if (volume == 0f || state == BopState.Idle || state == BopState.Pending) return
    withContext(Dispatchers.IO) {
        val bytes = when (state) {
            BopState.Success -> assets.open("boopify/result-success.wav").use { it.readBytes() }
            BopState.Error -> assets.open("boopify/result-error.wav").use { it.readBytes() }
            else -> Base64.decode(data.sound, Base64.DEFAULT)
        }
        val pcm = decodeBopWav(bytes)
        val track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(pcm.rate).setChannelMask(if (pcm.channels == 2) AudioFormat.CHANNEL_OUT_STEREO
                else AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.bytes.size).build()
        try {
            // MODE_STATIC is successfully constructed in STATE_NO_STATIC_DATA. Its first write
            // transitions to STATE_INITIALIZED; checking for that state before writing rejects
            // every valid static track.
            check(track.state != AudioTrack.STATE_UNINITIALIZED) { "Boopify audio output unavailable" }
            check(track.write(pcm.bytes, 0, pcm.bytes.size) == pcm.bytes.size) { "Boopify audio write failed" }
            check(track.state == AudioTrack.STATE_INITIALIZED) { "Boopify audio data unavailable" }
            track.setVolume(volume)
            track.play()
            delay(pcm.bytes.size.toLong() * 1000 / (pcm.rate * pcm.channels * 2) + 40)
        } finally {
            if (track.state == AudioTrack.STATE_INITIALIZED) track.stop()
            track.release()
        }
    }
}
