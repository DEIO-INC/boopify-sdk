package dev.boopify.compose

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import kotlin.math.exp
import java.util.IdentityHashMap

/** All artwork remains vector geometry, including mask cuts, silhouette rims and shadows. */
internal class BopRenderer(private val ink: Int, private val fill: Int, private val opacity: Float) {
    // Preserve native paths for static silhouettes. Moving artwork is sampled per frame.
    private val restingSilhouettes = IdentityHashMap<BopNode, Path>()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    fun draw(canvas: Canvas, width: Float, height: Float, variant: BopVariant, state: BopState,
             dark: Boolean, actionTime: Float?, elapsed: Float, animateResponse: Boolean) {
        val save = canvas.save()
        val side = minOf(width, height)
        canvas.translate((width - side) / 2f, (height - side) / 2f)
        canvas.scale(side / 100f, side / 100f)
        val cue = variant.response(state, elapsed, animateResponse)
        val time = cue?.let { it[0] * variant.duration } ?: actionTime
        val scene = variant.scene(dark, time != null)
        if (cue != null) {
            canvas.translate(50f + cue[1], 50f + cue[2])
            canvas.rotate(cue[3])
            canvas.scale(cue[4], cue[5])
            canvas.translate(-50f, -50f)
        }
        canvas.scale(100f / scene.size, 100f / scene.size)
        scene.nodes.forEach { drawNode(canvas, it, scene, time, null, 0f) }
        canvas.restoreToCount(save)
    }

    private fun drawNode(canvas: Canvas, node: BopNode, scene: BopScene, time: Float?,
                         inheritedDash: FloatArray?, inheritedPhase: Float) {
        val sampled = time?.let { sampleFrames(node.frames, it) }
        val group = node.children != null
        val alpha = resolve(if (group && sampled != null) sampled[6] else node.alpha)
        if (alpha <= 0f) return
        val save = canvas.save()
        val matrix = if (group && sampled != null) sampled else node.matrix
        matrix?.let { canvas.concat(affine(it)) }
        node.clip?.let { canvas.clipRect(it[0], it[1], it[0] + it[2], it[1] + it[3]) }
        val dash = node.dash ?: inheritedDash
        val phase = if (group && sampled != null) sampled[7] else inheritedPhase
        val layer = if (group && (node.isolate || alpha < 1f) ||
            !group && alpha < 1f && node.fill != "cut" && node.stroke != "cut" && node.fill != "half" && node.stroke != "half") {
            canvas.saveLayer(null, Paint().apply {
                this.alpha = (alpha * 255f).toInt()
                if (node.intersect) xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
            })
        } else null
        if (group) {
            if (node.shadow != null || node.rim != null) {
                val silhouette = if (time == null) restingSilhouettes.getOrPut(node) {
                    silhouetteChildren(node.children!!, null, dash, phase)
                } else silhouetteChildren(node.children!!, time, dash, phase)
                node.shadow?.let { drawShadow(canvas, silhouette, it, node.shadowColor) }
                node.rim?.let { rim ->
                    resetPaint()
                    paint.color = rim
                    paint.style = Paint.Style.STROKE
                    paint.strokeWidth = 3f
                    canvas.drawPath(silhouette, paint)
                }
            }
            if (node.blur > 0f) {
                // Nine vector samples work on API 24 hardware canvases as well as software.
                val offset = node.blur * 1.41421356f
                val sampler = Paint().apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.ADD) }
                for (y in -1..1) for (x in -1..1) {
                    val sample = canvas.save()
                    canvas.translate(x * offset, y * offset)
                    sampler.alpha = 16 * (if (x == 0) 2 else 1) * (if (y == 0) 2 else 1)
                    canvas.saveLayer(null, sampler)
                    node.children!!.forEach { drawNode(canvas, it, scene, time, dash, phase) }
                    canvas.restoreToCount(sample)
                }
            } else {
                node.children!!.forEach { drawNode(canvas, it, scene, time, dash, phase) }
            }
        } else {
            val path = if (sampled != null) makePath(node.commands!!, sampled) else node.path!!
            val bounds = RectF().also { path.computeBounds(it, true) }
            fun operation(value: String?, stroke: Boolean) {
                if (value == null || stroke && node.width <= 0f) return
                resetPaint()
                paint.style = if (stroke) Paint.Style.STROKE else Paint.Style.FILL
                paint.strokeWidth = node.width
                if (stroke && dash != null) paint.pathEffect = DashPathEffect(dash, phase)
                val localAlpha = (if (layer != null) 1f else alpha) * if (stroke) 1f else resolve(node.fillAlpha)
                when (value) {
                    "cut" -> { paint.color = Color.BLACK; paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_OUT) }
                    "half" -> { paint.color = ink; paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC) }
                    "ink" -> paint.color = ink
                    "fill" -> paint.color = fill
                    else -> if (value.startsWith("#")) paint.color = Color.parseColor(value) else {
                        paint.color = Color.WHITE
                        paint.shader = gradient(scene.paints.getValue(value), bounds)
                    }
                }
                val coverage = localAlpha * if (value == "half") .522f else 1f
                paint.alpha = (paint.alpha * coverage).toInt().coerceIn(0, 255)
                canvas.drawPath(path, paint)
            }
            if (node.strokeFirst) { operation(node.stroke, true); operation(node.fill, false) }
            else { operation(node.fill, false); operation(node.stroke, true) }
        }
        layer?.let(canvas::restoreToCount)
        canvas.restoreToCount(save)
    }

    private fun gradient(definition: BopGradient, bounds: RectF): Shader {
        val a = definition.axis
        val shader = if (a.size == 4) LinearGradient(a[0], a[1], a[2], a[3], definition.colors,
            definition.stops, Shader.TileMode.CLAMP)
        else RadialGradient(a[0], a[1], a[2].coerceAtLeast(.0001f), definition.colors,
            definition.stops, Shader.TileMode.CLAMP)
        shader.setLocalMatrix(Matrix().apply {
            setValues(floatArrayOf(bounds.width().coerceAtLeast(.0001f), 0f, bounds.left,
                0f, bounds.height().coerceAtLeast(.0001f), bounds.top, 0f, 0f, 1f))
        })
        return shader
    }

    private fun silhouetteChildren(nodes: List<BopNode>, time: Float?, dash: FloatArray?, phase: Float): Path {
        val union = Path()
        nodes.forEach { node ->
            val sampled = time?.let { sampleFrames(node.frames, it) }
            val group = node.children != null
            if (resolve(if (group && sampled != null) sampled[6] else node.alpha) <= 0f) return@forEach
            val localDash = node.dash ?: dash
            val localPhase = if (group && sampled != null) sampled[7] else phase
            val path = if (group) silhouetteChildren(node.children!!, time, localDash, localPhase) else {
                val geometry = if (sampled != null) makePath(node.commands!!, sampled) else node.path!!
                val surface = Path()
                fun add(value: String?, stroke: Boolean) {
                    if (value == null || stroke && node.width <= 0f) return
                    val shape = if (stroke) Path().also { expanded ->
                        resetPaint()
                        paint.style = Paint.Style.STROKE
                        paint.strokeWidth = node.width
                        if (localDash != null) paint.pathEffect = DashPathEffect(localDash, localPhase)
                        paint.getFillPath(geometry, expanded)
                    } else geometry
                    surface.op(shape, if (value == "cut") Path.Op.DIFFERENCE else Path.Op.UNION)
                }
                if (node.strokeFirst) { add(node.stroke, true); add(node.fill, false) }
                else { add(node.fill, false); add(node.stroke, true) }
                // Cuts must erase the existing mask, not an empty intermediate path.
                if (node.fill == "cut" || node.stroke == "cut") {
                    val cut = Path()
                    if (node.fill == "cut") cut.op(geometry, Path.Op.UNION)
                    if (node.stroke == "cut") {
                        resetPaint(); paint.style = Paint.Style.STROKE; paint.strokeWidth = node.width
                        if (localDash != null) paint.pathEffect = DashPathEffect(localDash, localPhase)
                        val expanded = Path(); paint.getFillPath(geometry, expanded); cut.op(expanded, Path.Op.UNION)
                    }
                    node.clip?.let { cut.op(rectangle(it), Path.Op.INTERSECT) }
                    node.matrix?.let { cut.transform(affine(it)) }
                    union.op(cut, Path.Op.DIFFERENCE)
                }
                surface
            }
            node.clip?.let { path.op(rectangle(it), Path.Op.INTERSECT) }
            (if (group && sampled != null) sampled else node.matrix)?.let { path.transform(affine(it)) }
            union.op(path, if (node.intersect) Path.Op.INTERSECT else Path.Op.UNION)
        }
        return union
    }

    /** A vector-only Gaussian approximation also works on API 24 hardware canvases. */
    private fun drawShadow(canvas: Canvas, silhouette: Path, shadow: FloatArray, color: Int) {
        val save = canvas.save()
        canvas.translate(shadow[0], shadow[1])
        val sigma = shadow[2]
        resetPaint()
        paint.color = color
        val baseAlpha = Color.alpha(color) * shadow[3]
        if (sigma <= 0f) {
            paint.alpha = baseAlpha.toInt().coerceIn(0, 255)
            canvas.drawPath(silhouette, paint)
        } else {
            // Differences between Gaussian tail samples form nested, translucent dilations.
            val passes = 12
            var previous = 0f
            for (i in passes downTo 1) {
                val radius = 3f * sigma * i / passes
                val coverage = .5f * exp(-.5f * radius * radius / (sigma * sigma))
                val alpha = ((coverage - previous) / (1f - previous)).coerceIn(0f, 1f)
                previous = coverage
                paint.alpha = (baseAlpha * alpha).toInt().coerceIn(0, 255)
                paint.style = Paint.Style.FILL_AND_STROKE
                paint.strokeWidth = radius * 2f
                canvas.drawPath(silhouette, paint)
            }
            paint.style = Paint.Style.FILL
            paint.alpha = (baseAlpha * .5f).toInt().coerceIn(0, 255)
            canvas.drawPath(silhouette, paint)
        }
        canvas.restoreToCount(save)
    }

    private fun resolve(value: Float) = if (value == -1f) opacity else value.coerceIn(0f, 1f)
    private fun resetPaint() {
        paint.reset(); paint.isAntiAlias = true; paint.strokeCap = Paint.Cap.ROUND; paint.strokeJoin = Paint.Join.ROUND
    }
    private fun affine(v: FloatArray) = Matrix().apply {
        setValues(floatArrayOf(v[0], v[2], v[4], v[1], v[3], v[5], 0f, 0f, 1f))
    }
    private fun rectangle(v: FloatArray) = Path().apply { addRect(v[0], v[1], v[0] + v[2], v[1] + v[3], Path.Direction.CW) }
}
