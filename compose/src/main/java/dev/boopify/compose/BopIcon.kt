package dev.boopify.compose

import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

public enum class BopStyle(internal val key: String) {
    Outline("outline"), Solid("solid"), Duotone("duotone"), Tonal("tonal"), Glass("glass"),
    ColorGlass("color-glass"), Enamel("enamel"), PocketInk("pocket-ink"), Chums("chums")
}
public enum class BopState { Idle, Action, Pending, Success, Error }
public enum class BopTrigger { Tap, Appear, Manual }

/** Set this at a theme boundary to inherit an application content color without a Material dependency. */
public val LocalBopContentColor = staticCompositionLocalOf { Color.Unspecified }

/**
 * A native vector icon loaded from assets/boopify/<name>.bop.
 * Controlled [state] wins over [trigger]. Changing [playKey] replays; [progress] scrubs a still
 * action without sound or a frame loop. Outcome states hold a representative pose.
 */
@Composable
public fun BopIcon(
    name: String,
    modifier: Modifier = Modifier,
    style: BopStyle = BopStyle.Outline,
    size: Dp = 24.dp,
    color: Color = LocalBopContentColor.current,
    fill: Color = Color.Unspecified,
    opacity: Float = .2f,
    dark: Boolean? = null,
    speed: Float = 1f,
    motion: Boolean = true,
    sound: Boolean = false,
    volume: Float = .55f,
    label: String? = null,
    trigger: BopTrigger = BopTrigger.Tap,
    state: BopState? = null,
    playKey: Int = 0,
    progress: Float? = null,
) {
    requireBopSlug(name)
    require(size.value.isFinite() && size.value in 1f..4096f) { "size must be between 1 and 4096 dp" }
    require(opacity.isFinite() && opacity in 0f..1f) { "opacity must be between 0 and 1" }
    require(speed.isFinite() && speed in .25f..3f) { "speed must be between 0.25 and 3" }
    require(volume.isFinite() && volume in 0f..1f) { "volume must be between 0 and 1" }
    require(progress == null || progress.isFinite() && progress in 0f..1f) { "progress must be between 0 and 1" }
    val context = LocalContext.current
    val assets = context.assets
    val isDark = dark ?: isSystemInDarkTheme()
    val ink = if (color == Color.Unspecified) {
        if (isDark) Color(0xfff6f6f8) else Color(0xff202023)
    } else color
    val renderer = remember(name, ink, fill, opacity) { BopRenderer(ink.toArgb(),
        (if (fill == Color.Unspecified) ink else fill).toArgb(), opacity) }
    val loaded by produceState<Result<BopData>?>(null, assets, name) {
        value = null
        value = withContext(Dispatchers.IO) { runCatching { BopAssets.load(assets, name) } }
    }
    val data = loaded?.getOrThrow()?.takeIf { it.slug == name }
    val variant = data?.styles?.getValue(style.key)
    var run by remember(name, trigger) { mutableIntStateOf(0) }
    val firstKey = remember(name, trigger) { playKey }
    var replayed by remember(name, trigger) { mutableStateOf(false) }
    SideEffect { if (playKey != firstKey) replayed = true }
    val effective = state ?: if (trigger == BopTrigger.Appear || run != 0 || replayed || playKey != firstKey) {
        BopState.Action
    } else BopState.Idle
    val prefersMotion = systemMotionEnabled()
    val animated = motion && prefersMotion
    val currentSound by rememberUpdatedState(sound)
    val currentVolume by rememberUpdatedState(volume)
    val currentSpeed by rememberUpdatedState(speed)
    val currentAnimated by rememberUpdatedState(animated)
    var elapsed by remember(name, style) { mutableFloatStateOf(0f) }
    var finished by remember(name, style) { mutableStateOf(false) }

    val eventTrigger = if (state == null) trigger else BopTrigger.Manual
    // Sound is tied only to a playback event. Styling, speed, volume and recomposition do not replay it.
    LaunchedEffect(data, effective, eventTrigger, run, playKey, progress != null) {
        if (data != null && progress == null && currentSound) {
            try { playBopSound(assets, data, effective, currentVolume) }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (error: Exception) { Log.w("Boopify", "Unable to play local icon sound", error) }
        }
    }
    LaunchedEffect(data, style, effective, eventTrigger, run, playKey, progress != null, animated) {
        elapsed = 0f
        finished = false
        if (data == null || variant == null || progress != null) return@LaunchedEffect
        val length = variant.durationFor(effective)
        val duration = if (effective == BopState.Pending && length > 0f) Float.POSITIVE_INFINITY else length
        if (!currentAnimated || duration == 0f) { finished = true; return@LaunchedEffect }
        var previous = withFrameNanos { it }
        while (elapsed < duration && currentAnimated) {
            val now = withFrameNanos { it }
            elapsed += (now - previous) / 1_000_000f * currentSpeed
            previous = now
            // Keep indefinitely pending clocks precise without growing the float indefinitely.
            if (effective == BopState.Pending) elapsed %= length
        }
        finished = true
    }
    // Device settings and the explicit motion switch can stop an existing animation immediately.
    val activeTime = when {
        effective == BopState.Pending || effective == BopState.Success || effective == BopState.Error -> null
        progress != null -> variant?.duration?.times(progress)?.takeIf { progress < 1f }
        effective == BopState.Action && animated && !finished -> elapsed
        else -> null
    }
    val interactive = state == null && trigger == BopTrigger.Tap
    val semantics = if (label != null) Modifier.semantics {
        contentDescription = label
        if (effective == BopState.Pending || effective == BopState.Success || effective == BopState.Error) {
            stateDescription = effective.name.lowercase()
        }
    } else Modifier
    val input = if (!interactive) Modifier else if (label != null) {
        Modifier.clickable(role = Role.Button, onClickLabel = label) { run++ }
    } else Modifier.pointerInput(name) { detectTapGestures { run++ } }
    Canvas(modifier.size(size).then(input).then(semantics)) {
        if (variant != null) drawIntoCanvas { canvas ->
            renderer.draw(canvas.nativeCanvas, this.size.width, this.size.height, variant, effective,
                isDark, activeTime, elapsed, animated && progress == null && !finished)
        }
    }
}

@Composable
private fun systemMotionEnabled(): Boolean {
    val resolver = LocalContext.current.contentResolver
    fun read() = Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f
    var enabled by remember(resolver) { mutableStateOf(read()) }
    DisposableEffect(resolver) {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) { enabled = read() }
        }
        resolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE), false, observer)
        onDispose { resolver.unregisterContentObserver(observer) }
    }
    return enabled
}
