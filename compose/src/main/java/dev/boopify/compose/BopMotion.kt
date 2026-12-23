package dev.boopify.compose

internal data class BopFrame(val time: Float, val values: FloatArray, val ease: FloatArray?)

internal fun requireBopSlug(slug: String) {
    require(Regex("[a-z0-9]+(?:-[a-z0-9]+)*").matches(slug)) {
        "Boopify requires a lowercase, hyphen-separated icon slug"
    }
}

/** The easing belongs to the frame at the beginning of the interval. */
internal fun sampleFrames(frames: List<BopFrame>, time: Float): FloatArray? {
    if (frames.isEmpty() || time < frames.first().time) return null
    if (time >= frames.last().time) return frames.last().values
    var low = 0
    var high = frames.lastIndex
    while (high - low > 1) {
        val middle = (low + high) / 2
        if (frames[middle].time <= time) low = middle else high = middle
    }
    val a = frames[low]
    val b = frames[high]
    val span = b.time - a.time
    val fraction = if (span > 0) (time - a.time) / span else 0f
    val eased = cubicEase(fraction, a.ease)
    return FloatArray(a.values.size) { a.values[it] + (b.values[it] - a.values[it]) * eased }
}

internal fun cubicEase(value: Float, control: FloatArray?): Float {
    val x = value.coerceIn(0f, 1f)
    if (control == null || x == 0f || x == 1f) return x
    fun coordinate(t: Float, a: Float, b: Float): Float {
        val u = 1f - t
        return 3f * u * u * t * a + 3f * u * t * t * b + t * t * t
    }
    var low = 0f
    var high = 1f
    repeat(14) {
        val t = (low + high) / 2f
        if (coordinate(t, control[0], control[2]) < x) low = t else high = t
    }
    return coordinate((low + high) / 2f, control[1], control[3])
}
