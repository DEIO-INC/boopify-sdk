# Boopify for Flutter

Local native vector icons, drawn by `CustomPainter`. Artwork stays in compiled
`.bop` JSON; playback never evaluates JavaScript, loads a WebView, parses SVG, or
uses raster animations. Only the requested icon is decoded and cached.

Requires Dart 3.6+, Flutter 3.27+ and the `audioplayers` dependency from
`pubspec.yaml`. Verified with Flutter 3.35.2. The resolved audio plugin may impose
a newer Flutter requirement; the tested audioplayers 6.7.1 requires Flutter 3.35.
For native sound, the tested Darwin plugin requires iOS 13+ / macOS 10.15+;
Flutter itself sets the effective Android minimum. No network or microphone
permission is required for these local sounds. Native builds must register the
Flutter plugins normally. Audio is optional and defaults to off.

## Install

Run this in your Flutter app.

```sh
flutter pub add "boopify:{git: {url: https://github.com/DEIO-INC/boopify-sdk.git, ref: '0.2.0', path: flutter}}"
```

Flutter installs the 100 icons through the package asset manifest.

[Install purchased icons](../LICENSED-ICONS.md) in the **consumer app's**
`assets/boopify/`. Declare that directory in the consumer's pubspec and rebuild:

```yaml
flutter:
  assets:
    - assets/boopify/
```

The runtime first looks for `assets/boopify/<slug>.bop` in the host app, then
`packages/boopify/assets/boopify/<slug>.bop` in the package. Slugs must match
`[a-z0-9]+(-[a-z0-9]+)*`; arbitrary paths and remote URLs are rejected. Missing or
unsupported assets report a `FlutterError` and retain the widget's requested
layout size. New assets become available through the app's normal asset build.

## Use

```dart
import 'package:boopify/boopify.dart';

const BopIcon('heart'); // 24 units, outline, plays on tap
const BopIcon('camera', style: BopStyle.colorGlass, size: 48);
const BopIcon('receipt', state: BopState.pending, label: 'Processing receipt');
const BopIcon('save-as', state: BopState.success, sound: true, label: 'Saved');
```

For manual replay, keep an integer in your widget state and increment it:

```dart
BopIcon('bell', trigger: BopTrigger.manual, playKey: replayCount)
```

For deterministic scrubbing or static previews:

```dart
BopIcon('ticket', style: BopStyle.pocketInk, progress: sliderValue)
```

`progress` holds an action pose from 0 to 1 (1 is the resting artwork), including
under reduced motion, and starts no animation or audio. Controlled pending,
success, and error each hold their own still pose when progress is supplied.

## Public API

`BopIcon(String name, {Key? key, BopStyle style = BopStyle.outline,
double size = 24, Color? color, Color? fill, double opacity = 0.2, bool? dark,
double speed = 1, bool motion = true, bool sound = false, double volume = 0.55,
String? label, BopTrigger trigger = BopTrigger.tap, BopState? state,
int playKey = 0, double? progress})`

- `BopStyle`: `outline`, `solid`, `duotone`, `tonal`, `glass`, `colorGlass`,
  `enamel`, `pocketInk`, `chums`.
- `BopState`: `idle`, `action`, `pending`, `success`, `error`.
- `BopTrigger`: `tap`, `appear`, `manual`.

Color inherits `IconTheme` when supplied, otherwise uses `#202023` in light and
`#f6f6f8` in dark. `fill` defaults to that ink; `opacity` affects duotone fill only
(0–1). `dark: null` follows `MediaQuery.platformBrightness`. `speed` is 0.25–3;
size is 1–4096 logical units and volume is 0–1.

An explicit state supersedes gestures. Action plays once and returns to the
resting artwork. Pending repeats until the state changes. Success and error
each land in a distinct pose. Changing `playKey` restarts the current state, or plays action when
uncontrolled. No ticker remains active for a resting or settled result icon.
`motion: false` and `MediaQuery.disableAnimations` hold the still pose for
the current state. Disposal stops the ticker and releases the widget's audio player.

Without a label, the icon is decorative and excluded from semantics. A supplied
label exposes image semantics, status text, and a tap action for a tap-triggered
uncontrolled icon. For an icon inside an already labeled button, omit the label
to avoid duplicate accessibility announcements.

Sound uses the original stereo action WAV embedded in each `.bop`, or the two
status WAVs. It plays once per explicit playback event, never on ordinary
rebuilds or hovering. Each icon owns its player, so independent icons can overlap.
Device audio failures do not interrupt vector playback. Device output still
depends on platform audio policy and the user's volume settings. Shadows, blur,
rim antialiasing, and gradient sampling can vary slightly across renderers.

See [example/main.dart](example/main.dart) for a consumer screen. Place it in a
normal Flutter application's `lib/main.dart` after adding the dependency.

## Verify

From the `flutter` directory, run the widget tests with the bundled artwork.

```sh
FLUTTER_SUPPRESS_ANALYTICS=true flutter pub get
FLUTTER_SUPPRESS_ANALYTICS=true flutter analyze
FLUTTER_SUPPRESS_ANALYTICS=true BOOPIFY_QA_OUTPUT=/tmp/boopify-qa flutter test
```

Widget tests cover asset lookup/caching, playback and disposal, manual control,
reduced motion, outcome poses, semantics, masking, tonal replacement,
clipping, color inheritance, and all catalog styles. When `BOOPIFY_QA_OUTPUT`
is set, they export light/dark vector-rendered galleries there. No generated
artifacts or Flutter caches belong in this source directory.
