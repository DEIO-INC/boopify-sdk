/// Native vector Boopify widgets. No network, SVG parser, or WebView is used.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

part 'src/data.dart';
part 'src/painter.dart';

enum BopStyle {
  outline,
  solid,
  duotone,
  tonal,
  glass,
  colorGlass,
  enamel,
  pocketInk,
  chums;

  String get _key => switch (this) {
    colorGlass => 'color-glass',
    pocketInk => 'pocket-ink',
    _ => name,
  };
}

enum BopState { idle, action, pending, success, error }

enum BopTrigger { tap, appear, manual }

/// A local vector icon with optional gesture, status, and sound feedback.
///
/// [state] controls playback when supplied; otherwise [trigger] applies.
/// Change [playKey] to replay. [progress] holds an exact action pose, including
/// when reduced motion is enabled, and never starts playback or sound.
class BopIcon extends StatefulWidget {
  const BopIcon(
    this.name, {
    super.key,
    this.style = BopStyle.outline,
    this.size = 24,
    this.color,
    this.fill,
    this.opacity = 0.2,
    this.dark,
    this.speed = 1,
    this.motion = true,
    this.sound = false,
    this.volume = 0.55,
    this.label,
    this.trigger = BopTrigger.tap,
    this.state,
    this.playKey = 0,
    this.progress,
  }) : assert(size >= 1 && size <= 4096),
       assert(opacity >= 0 && opacity <= 1),
       assert(speed >= 0.25 && speed <= 3),
       assert(volume >= 0 && volume <= 1),
       assert(progress == null || (progress >= 0 && progress <= 1));

  /// A lowercase slug, e.g. `heart` or `payment-approved`.
  final String name;
  final BopStyle style;
  final double size;
  final Color? color;
  final Color? fill;

  /// Duotone fill opacity; this is not the entire widget's opacity.
  final double opacity;

  /// Null follows the surrounding platform brightness.
  final bool? dark;
  final double speed;
  final bool motion;
  final bool sound;
  final double volume;

  /// Null excludes the complete icon from accessibility semantics.
  final String? label;
  final BopTrigger trigger;
  final BopState? state;
  final int playKey;
  final double? progress;

  @override
  State<BopIcon> createState() => _BopIconState();
}

class _BopIconState extends State<BopIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this);
  AssetBundle? _bundle;
  _IconData? _data;
  AudioPlayer? _audio;
  Future<void> _audioQueue = Future<void>.value();
  int _loadId = 0;
  int _soundId = 0;
  bool _motion = true;
  bool _action = false;
  bool _hasStarted = false;
  BopState get _state =>
      widget.state ?? (_action ? BopState.action : BopState.idle);

  @override
  void initState() {
    super.initState();
    _validate();
    _clock.addStatusListener((status) {
      if (status == AnimationStatus.completed && _state == BopState.action) {
        setState(() => _action = false);
      }
    });
  }

  void _validate() {
    if (!RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(widget.name)) {
      throw ArgumentError.value(
        widget.name,
        'name',
        'Expected a safe icon slug',
      );
    }
    for (final range in <(String, double, double, double)>[
      ('size', widget.size, 1, 4096),
      ('opacity', widget.opacity, 0, 1),
      ('speed', widget.speed, 0.25, 3),
      ('volume', widget.volume, 0, 1),
      if (widget.progress case final value?) ('progress', value, 0, 1),
    ]) {
      if (!range.$2.isFinite || range.$2 < range.$3 || range.$2 > range.$4) {
        throw ArgumentError.value(
          range.$2,
          range.$1,
          'Outside supported range',
        );
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    final motion = widget.motion && !MediaQuery.disableAnimationsOf(context);
    final changedMotion = _motion != motion;
    _motion = motion;
    if (!identical(bundle, _bundle)) {
      _bundle = bundle;
      _load();
    } else if (changedMotion && _data != null) {
      _start(playSound: false);
    }
  }

  @override
  void didUpdateWidget(BopIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    _validate();
    final motion = widget.motion && !MediaQuery.disableAnimationsOf(context);
    final changedMotion = _motion != motion;
    _motion = motion;
    if (widget.name != oldWidget.name) {
      _load();
    } else if (widget.style != oldWidget.style ||
        widget.state != oldWidget.state ||
        widget.playKey != oldWidget.playKey ||
        widget.trigger != oldWidget.trigger ||
        widget.progress != oldWidget.progress ||
        widget.speed != oldWidget.speed ||
        widget.motion != oldWidget.motion ||
        changedMotion) {
      final replay = widget.playKey != oldWidget.playKey;
      if (replay && widget.state == null) _action = true;
      _start(playSound: replay || widget.state != oldWidget.state);
    } else if (!widget.sound && oldWidget.sound) {
      _stopSound();
    }
  }

  Future<void> _load() async {
    final id = ++_loadId;
    _clock.stop();
    _stopSound();
    _data = null;
    try {
      final data = await _Assets.icon(_bundle!, widget.name);
      if (!mounted || id != _loadId) return;
      setState(() {
        _data = data;
        _action = widget.state == null && widget.trigger == BopTrigger.appear;
        _hasStarted = true;
        _start();
      });
    } catch (error, stack) {
      if (!mounted || id != _loadId) return;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'boopify',
          context: ErrorDescription('loading local icon ${widget.name}'),
        ),
      );
    }
  }

  void _start({bool playSound = true}) {
    _clock.stop();
    _stopSound();
    if (_data == null) return;
    if (widget.progress != null) {
      _clock.value = 0;
      return;
    }
    final state = _state;
    final duration = _data!.styles[widget.style._key]!.durationFor(state);
    _clock.duration = Duration(
      microseconds: math.max(1, (duration * 1000 / widget.speed).round()),
    );
    _clock.value = _motion ? 0 : 1;
    if (playSound &&
        widget.sound &&
        state != BopState.idle &&
        state != BopState.pending) {
      _playSound(state);
    }
    if (!_motion || duration <= 0) return;
    if (state == BopState.pending) {
      _clock.repeat();
    } else {
      _clock.forward();
    }
  }

  void _tap() {
    if (_data == null || widget.state != null || widget.progress != null)
      return;
    setState(() {
      _action = true;
      _start();
    });
  }

  void _stopSound() {
    _soundId++;
    final audio = _audio;
    if (audio != null) {
      _audioQueue = _audioQueue
          .then((_) => audio.stop())
          .catchError((Object _) {});
    }
  }

  void _playSound(BopState state) {
    final id = _soundId;
    final data = _data!;
    final bundle = _bundle!;
    final volume = widget.volume;
    _audioQueue = _audioQueue
        .then((_) async {
          final bytes = switch (state) {
            BopState.success => await _Assets.bytes(
              bundle,
              'result-success.wav',
            ),
            BopState.error => await _Assets.bytes(bundle, 'result-error.wav'),
            _ => data.sound,
          };
          if (!mounted || id != _soundId) return;
          final audio = _audio ??= (AudioPlayer()..positionUpdater = null);
          await audio.play(
            BytesSource(bytes, mimeType: 'audio/wav'),
            volume: volume,
          );
          if (!mounted || id != _soundId) await audio.stop();
        })
        .catchError((Object _) {
          // Sound is optional. Device audio failures must not interrupt the icon.
        });
  }

  @override
  void dispose() {
    ++_loadId;
    ++_soundId;
    _clock.dispose();
    final audio = _audio;
    if (audio != null) {
      unawaited(audio.dispose().catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        widget.dark ??
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final inheritedColor = context
        .dependOnInheritedWidgetOfExactType<IconTheme>()
        ?.data
        .resolve(context)
        .color;
    final ink =
        widget.color ?? inheritedColor ?? Color(dark ? 0xfff6f6f8 : 0xff202023);
    Widget child = SizedBox.square(
      dimension: widget.size,
      child: _data == null
          ? null
          : CustomPaint(
              painter: _BopPainter(
                data: _data!,
                style: widget.style,
                clock: _clock,
                state: _state,
                motion: _motion,
                dark: dark,
                ink: ink,
                fill: widget.fill ?? ink,
                opacity: widget.opacity,
                progress: widget.progress,
              ),
            ),
    );
    final interactive =
        widget.state == null &&
        widget.trigger == BopTrigger.tap &&
        widget.progress == null;
    if (interactive) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _tap,
        child: child,
      );
    }
    if (widget.label case final label?) {
      final status = _state;
      child = Semantics(
        label: label,
        value: status == BopState.idle || status == BopState.action
            ? null
            : status.name,
        image: true,
        button: interactive,
        onTap: interactive ? _tap : null,
        child: ExcludeSemantics(child: child),
      );
    } else {
      child = ExcludeSemantics(child: child);
    }
    assert(_data == null || _hasStarted);
    return child;
  }
}
