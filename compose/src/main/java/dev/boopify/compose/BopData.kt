package dev.boopify.compose

import android.content.res.AssetManager
import android.graphics.Path
import android.util.LruCache
import org.json.JSONArray
import org.json.JSONObject

internal data class BopGradient(val axis: FloatArray, val colors: IntArray, val stops: FloatArray)

internal data class BopNode(
    val commands: String?, val points: FloatArray?, val path: Path?,
    val children: List<BopNode>?, val matrix: FloatArray?, val alpha: Float,
    val clip: FloatArray?, val isolate: Boolean, val fill: String?, val stroke: String?,
    val width: Float, val fillAlpha: Float, val strokeFirst: Boolean,
    val frames: List<BopFrame>, val dash: FloatArray?, val shadow: FloatArray?,
    val shadowColor: Int, val rim: Int?, val intersect: Boolean, val blur: Float,
)

internal data class BopScene(val size: Float, val nodes: List<BopNode>, val paints: Map<String, BopGradient>)
internal data class BopVariant(
    val duration: Float, val light: BopScene, val dark: BopScene?,
    val rest: BopScene?, val restDark: BopScene?,
    val gestures: Map<String, List<BopFrame>>,
) {
    fun durationFor(state: BopState): Float = if (state == BopState.Action) duration
        else gestures[state.name.lowercase()]?.lastOrNull()?.time ?: 0f

    fun response(state: BopState, elapsed: Float, animate: Boolean): FloatArray? {
        val frames = gestures[state.name.lowercase()] ?: return null
        val end = frames.lastOrNull()?.time?.takeIf { it > 0f } ?: return null
        val time = when {
            state == BopState.Pending -> if (animate) elapsed % end else end * .46f
            animate -> elapsed
            else -> end
        }
        return sampleFrames(frames, time)?.takeIf { it.size == 6 }
    }

    fun scene(dark: Boolean, action: Boolean): BopScene = if (action) {
        if (dark) this.dark ?: light else light
    } else {
        if (dark) restDark ?: rest ?: this.dark ?: light else rest ?: light
    }
}
internal data class BopData(val slug: String, val sound: String, val styles: Map<String, BopVariant>)

/** Bounded, process-local cache. No catalog scan, network access, or per-frame JSON parsing. */
internal object BopAssets {
    private data class Key(val assets: AssetManager, val slug: String)
    private val cache = LruCache<Key, BopData>(12)

    @Synchronized fun load(assets: AssetManager, slug: String): BopData {
        requireBopSlug(slug)
        val key = Key(assets, slug)
        cache.get(key)?.let { return it }
        val json = assets.open("boopify/$slug.bop").bufferedReader(Charsets.UTF_8).use { it.readText() }
        val root = JSONObject(json)
        require(root.getInt("schema") == 1 && root.getString("slug") == slug) { "Invalid Boopify schema or slug: $slug" }
        val styles = root.getJSONObject("styles").let { variants ->
            variants.keys().asSequence().associateWith { name ->
                variants.getJSONObject(name).let {
                    BopVariant(it.getDouble("duration").toFloat(), scene(it.getJSONObject("light")),
                        it.optJSONObject("dark")?.let(::scene), it.optJSONObject("rest")?.let(::scene),
                        it.optJSONObject("restDark")?.let(::scene),
                        it.optJSONObject("gestures")?.let { cues ->
                            cues.keys().asSequence().associateWith { key -> cues.getJSONArray(key).frames() }
                        } ?: emptyMap())
                }
            }
        }
        return BopData(slug, root.getString("sound"), styles).also { cache.put(key, it) }
    }

    private fun scene(json: JSONObject): BopScene {
        val paints = json.optJSONObject("paints")?.let { definitions ->
            definitions.keys().asSequence().associateWith { name ->
                val paint = definitions.getJSONObject(name)
                val stops = paint.getJSONArray("stops")
                BopGradient(paint.getJSONArray("axis").floats(), IntArray(stops.length()) { i ->
                    val stop = stops.getJSONObject(i)
                    val color = android.graphics.Color.parseColor(stop.getString("color"))
                    (color and 0x00ffffff) or ((stop.optDouble("alpha", 1.0) * 255).toInt().coerceIn(0, 255) shl 24)
                }, FloatArray(stops.length()) { stops.getJSONObject(it).getDouble("at").toFloat() })
            }
        } ?: emptyMap()
        return BopScene(json.getDouble("size").toFloat(), json.getJSONArray("nodes").nodes(), paints)
    }

    private fun JSONArray.frames(): List<BopFrame> = List(length()) { i ->
        val key = getJSONObject(i)
        BopFrame(key.getDouble("t").toFloat(), key.getJSONArray("v").floats(), key.optJSONArray("ease")?.floats())
    }

    private fun JSONArray.nodes(): List<BopNode> = List(length()) { index ->
        val node = getJSONObject(index)
        val commands = node.optionalString("cmd")
        val points = node.optJSONArray("p")?.floats()
        BopNode(commands, points, if (commands != null && points != null) makePath(commands, points) else null,
            node.optJSONArray("children")?.nodes(), node.optJSONArray("matrix")?.floats(),
            node.optDouble("alpha", 1.0).toFloat(), node.optJSONArray("clip")?.floats(),
            node.optBoolean("isolate"), node.optionalString("fill"), node.optionalString("stroke"),
            node.optDouble("width", 1.0).toFloat(), node.optDouble("fillAlpha", 1.0).toFloat(),
            node.optBoolean("first"), node.optJSONArray("frames")?.frames() ?: emptyList(), node.optJSONArray("dash")?.floats(), node.optJSONArray("shadow")?.floats(),
            node.optionalString("shadowColor")?.let(android.graphics.Color::parseColor) ?: android.graphics.Color.BLACK,
            node.optionalString("rim")?.let(android.graphics.Color::parseColor),
            node.optBoolean("intersect"), node.optDouble("blur", 0.0).toFloat())
    }

    private fun JSONObject.optionalString(key: String): String? = if (has(key) && !isNull(key)) getString(key) else null
    private fun JSONArray.floats() = FloatArray(length()) { getDouble(it).toFloat() }
}

internal fun makePath(commands: String, points: FloatArray): Path = Path().apply {
    fillType = Path.FillType.WINDING
    var i = 0
    commands.forEach { command ->
        when (command) {
            'M' -> { moveTo(points[i], points[i + 1]); i += 2 }
            'L' -> { lineTo(points[i], points[i + 1]); i += 2 }
            'Q' -> { quadTo(points[i], points[i + 1], points[i + 2], points[i + 3]); i += 4 }
            'C' -> { cubicTo(points[i], points[i + 1], points[i + 2], points[i + 3], points[i + 4], points[i + 5]); i += 6 }
            'Z' -> close()
            else -> error("Unknown Boopify path command: $command")
        }
    }
    require(i == points.size) { "Boopify path coordinate count does not match its commands" }
}
