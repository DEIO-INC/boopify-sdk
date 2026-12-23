# Boopify for Jetpack Compose

Native Android vector drawing for schema-1 `.bop` files. Requires Android API 24+, JDK 17,
Gradle 8.10.2, Android Gradle Plugin 8.8.2 and Kotlin/Compose compiler 2.1.20. The starter
uses Compose 1.7.8 and compile SDK 35. No server, WebView, SVG parser or raster animation.

Add Boopify to the existing `dependencyResolutionManagement.repositories` block in `settings.gradle.kts`. Keep Google and Maven Central for Android dependencies.

```kotlin
maven {
    url = uri("https://boopify.design/maven")
    content { includeGroup("design.boopify") }
}
```

In the app module’s `build.gradle.kts`, add the dependency and sync Gradle.

```kotlin
dependencies {
    implementation("design.boopify:compose:0.2.0")
}
```

The library includes 100 icons. [Install additional icons](../LICENSED-ICONS.md) in your app module’s `src/main/assets/boopify/` directory.

```kotlin
import dev.boopify.compose.*
import androidx.compose.runtime.*
import androidx.compose.ui.unit.dp

BopIcon("download", label = "Download") // 24 dp, outline, tap to play

BopIcon(
    "download",
    style = BopStyle.ColorGlass,
    size = 48.dp,
    state = BopState.Pending, // controlled state supersedes trigger
    label = "Downloading",
)

var replay by remember { mutableIntStateOf(0) }
BopIcon("check-circle", trigger = BopTrigger.Manual, playKey = replay,
    state = BopState.Success, sound = true, volume = .55f, label = "Saved")
// Increment replay from your own button or event to play again.

BopIcon("download", progress = .38f, motion = false) // exact, silent action pose
```

`BopIcon(name, modifier, style, size, color, fill, opacity, dark, speed, motion, sound,
volume, label, trigger, state, playKey, progress)` exposes the complete native interface.
Defaults are `Outline`, `24.dp`, inherited ink, ink fill, `.2f` duotone opacity,
automatic dark theme, `1f` speed, motion enabled, sound disabled, `.55f` volume,
decorative label, `Tap`, uncontrolled state, `0` play key and no progress.

Styles are `Outline`, `Solid`, `Duotone`, `Tonal`, `Glass`, `ColorGlass`, `Enamel`,
`PocketInk`, `Chums`; states are `Idle`, `Action`, `Pending`, `Success`, `Error`;
triggers are `Tap`, `Appear`, `Manual`. Speed accepts `.25f..3f`; opacity, volume
and progress accept `0f..1f`. Invalid slugs and out-of-range values fail explicitly.

`color` and `fill` are Compose `Color`s. Provide `LocalBopContentColor` at your theme
boundary to inherit your app's content color without requiring Material. Otherwise the
ink is `#202023` in light mode and `#f6f6f8` in dark mode. Explicit `dark` overrides
the system theme. Set `label` for accessible descriptions; absent labels are decorative.
Labeled tap icons also support keyboard and accessibility activation.

Actions return to resting artwork after one run. `playKey` changes restart playback;
`Manual` starts at rest. `progress` freezes an action pose, including when motion is
disabled. Progress `1` uses the resting artwork. Pending loops until an outcome
arrives. Success and error each land in a distinct pose. Scrubbing and Android's
disabled animation setting hold the current state's still pose. A resting icon has
no frame loop. Assets are parsed off the UI thread and cached in a bounded 12-icon cache.

Sound plays only for action/success/error playback events. It never starts because of
recomposition, styling, a sound-toggle change or scrubbing. Playback uses local PCM through
`AudioTrack`, defaults off, and releases output on completion, replay or disposal. Device
audio-output errors are logged without interrupting the icon. Shadows use a vector-only
blur approximation; antialiasing and blur can vary from SVG or other native platforms.

`examples/BopIconExample.kt` is a small Compose screen covering all nine styles, all
five states, automatic tapping, manual replay, sound, dark mode, motion and scrubbing.
Copy it into an Activity using `setContent { BopIconExample() }`; the host needs
`androidx.activity:activity-compose:1.10.1` and `androidx.compose.foundation:foundation:1.7.8`.

Checks: `gradle assembleDebug testDebugUnitTest` runs frame-delay/easing, safe-slug and
PCM/WAV tests. On a connected device, `gradle connectedDebugAndroidTest`
draws every bundled icon in every style, theme and state, and checks tonal masking and
result PCM decoding. Keep builds and caches outside this source folder when preparing
the distribution.

The library build, six JVM tests and lint passed with the versions above. Four
instrumentation tests passed on an Android 36 Google APIs ARM64 emulator, including
9,000 renders across 100 icons, nine styles, two themes and five states.
API 24 is the supported minimum and remains untested on a physical device.
