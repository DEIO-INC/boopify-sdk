part of '../boopify.dart';

typedef _Json = Map<String, dynamic>;

List<double> _numbers(dynamic value) =>
    (value as List).map((n) => (n as num).toDouble()).toList(growable: false);
double _number(dynamic value, [double fallback = 1]) =>
    value == null ? fallback : (value as num).toDouble();
Color _hex(String value) =>
    Color(0xff000000 | int.parse(value.substring(1), radix: 16));
Float64List _matrix(List<double> v) => Float64List.fromList([
  v[0],
  v[1],
  0,
  0,
  v[2],
  v[3],
  0,
  0,
  0,
  0,
  1,
  0,
  v[4],
  v[5],
  0,
  1,
]);

class _Assets {
  static final _icons = Expando<Map<String, Future<_IconData>>>();
  static final _sounds = Expando<Map<String, Future<Uint8List>>>();

  static Future<ByteData> _load(AssetBundle bundle, String file) async {
    try {
      return await bundle.load('assets/boopify/$file');
    } on FlutterError {
      return bundle.load('packages/boopify/assets/boopify/$file');
    }
  }

  static Future<Uint8List> bytes(AssetBundle bundle, String file) {
    final cache = _sounds[bundle] ??= {};
    return cache.putIfAbsent(file, () async {
      final data = await _load(bundle, file);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    });
  }

  static Future<_IconData> icon(AssetBundle bundle, String slug) {
    final cache = _icons[bundle] ??= {};
    return cache.putIfAbsent(slug, () async {
      final data = await _load(bundle, '$slug.bop');
      final json =
          jsonDecode(
                utf8.decode(
                  data.buffer.asUint8List(
                    data.offsetInBytes,
                    data.lengthInBytes,
                  ),
                ),
              )
              as _Json;
      if (json['schema'] != 1 || json['slug'] != slug) {
        throw FormatException('Unsupported or mismatched Boopify: $slug');
      }
      return _IconData(json);
    });
  }
}

class _IconData {
  _IconData(_Json json)
    : styles = (json['styles'] as _Json).map(
        (key, value) => MapEntry(key, _StyleData(value as _Json)),
      ),
      _sound = json['sound'] as String;
  final Map<String, _StyleData> styles;
  final String _sound;
  late final Uint8List sound = base64Decode(_sound);
}

class _StyleData {
  _StyleData(_Json json)
    : duration = _number(json['duration']),
      gestures = ((json['gestures'] as _Json?) ?? {}).map(
        (key, value) => MapEntry(
          key,
          (value as List)
              .map((f) => _Frame(f as _Json))
              .toList(growable: false),
        ),
      ),
      light = _Scene(json['light'] as _Json),
      dark = json['dark'] == null ? null : _Scene(json['dark'] as _Json),
      rest = json['rest'] == null ? null : _Scene(json['rest'] as _Json),
      restDark = json['restDark'] == null
          ? null
          : _Scene(json['restDark'] as _Json);
  final double duration;
  final Map<String, List<_Frame>> gestures;
  double durationFor(BopState state) =>
      state == BopState.action ? duration : gestures[state.name]?.last.t ?? 0;
  List<double>? response(BopState state, double phase, bool animate) {
    final keys = gestures[state.name];
    if (keys == null || keys.isEmpty) return null;
    final fraction = animate
        ? phase
        : state == BopState.pending
        ? .46
        : 1.0;
    return _sample(keys, fraction * keys.last.t);
  }

  final _Scene light;
  final _Scene? dark, rest, restDark;
  _Scene scene(bool night, bool action) => action
      ? (night ? dark : null) ?? light
      : (night ? restDark : null) ?? rest ?? (night ? dark : null) ?? light;
}

class _Scene {
  _Scene(_Json json)
    : size = _number(json['size']),
      nodes = (json['nodes'] as List)
          .map((n) => _Node(n as _Json))
          .toList(growable: false),
      paints = ((json['paints'] as _Json?) ?? {}).map(
        (key, value) => MapEntry(key, _Gradient(value as _Json)),
      );
  final double size;
  final List<_Node> nodes;
  final Map<String, _Gradient> paints;
}

class _Gradient {
  _Gradient(_Json json)
    : axis = _numbers(json['axis']),
      stops = (json['stops'] as List)
          .map((s) => _number(s['at']))
          .toList(growable: false),
      colors = (json['stops'] as List)
          .map(
            (s) => _hex(
              s['color'] as String,
            ).withValues(alpha: _number(s['alpha'])),
          )
          .toList(growable: false);
  final List<double> axis, stops;
  final List<Color> colors;
  ui.Shader shader(Rect bounds) {
    // SVG gradients are specified in the object's untransformed bounding box.
    final transform = _matrix([
      bounds.width,
      0,
      0,
      bounds.height,
      bounds.left,
      bounds.top,
    ]);
    if (axis.length == 3) {
      return ui.Gradient.radial(
        Offset(axis[0], axis[1]),
        axis[2],
        colors,
        stops,
        TileMode.clamp,
        transform,
      );
    }
    return ui.Gradient.linear(
      Offset(axis[0], axis[1]),
      Offset(axis[2], axis[3]),
      colors,
      stops,
      TileMode.clamp,
      transform,
    );
  }
}

class _Frame {
  _Frame(_Json json)
    : t = _number(json['t']),
      v = _numbers(json['v']),
      ease = json['ease'] == null ? null : _numbers(json['ease']);
  final double t;
  final List<double> v;
  final List<double>? ease;
}

class _Node {
  _Node(_Json json)
    : commands = json['cmd'] as String?,
      points = json['p'] == null ? null : _numbers(json['p']),
      children = (json['children'] as List?)
          ?.map((n) => _Node(n as _Json))
          .toList(growable: false),
      matrix = json['matrix'] == null ? null : _numbers(json['matrix']),
      frames = (json['frames'] as List?)
          ?.map((f) => _Frame(f as _Json))
          .toList(growable: false),
      dash = json['dash'] == null ? null : _numbers(json['dash']),
      clip = json['clip'] == null ? null : _numbers(json['clip']),
      shadow = json['shadow'] == null ? null : _numbers(json['shadow']),
      shadowColor = json['shadowColor'] == null
          ? null
          : _hex(json['shadowColor'] as String),
      rim = json['rim'] == null ? null : _hex(json['rim'] as String),
      fill = json['fill'] as String?,
      stroke = json['stroke'] as String?,
      alpha = _number(json['alpha']),
      fillAlpha = _number(json['fillAlpha']),
      width = _number(json['width']),
      first = json['first'] == true,
      blur = (json['blur'] as num?)?.toDouble() ?? 0,
      intersect = json['intersect'] == true,
      isolate = json['isolate'] == true;
  final String? commands, fill, stroke;
  final List<double>? points, matrix, dash, clip, shadow;
  final List<_Node>? children;
  final List<_Frame>? frames;
  final Color? shadowColor, rim;
  final double alpha, fillAlpha, width, blur;
  final bool first, isolate, intersect;
  late final Path? path = commands == null ? null : makePath(points!);

  Path makePath(List<double> values) {
    final p = Path();
    var i = 0;
    for (final command in commands!.codeUnits) {
      switch (command) {
        case 77:
          p.moveTo(values[i++], values[i++]);
        case 76:
          p.lineTo(values[i++], values[i++]);
        case 81:
          p.quadraticBezierTo(
            values[i++],
            values[i++],
            values[i++],
            values[i++],
          );
        case 67:
          p.cubicTo(
            values[i++],
            values[i++],
            values[i++],
            values[i++],
            values[i++],
            values[i++],
          );
        case 90:
          p.close();
        default:
          throw FormatException('Unsupported Boopify path command $command');
      }
    }
    return p;
  }

  List<double>? sample(double? time) => _sample(frames, time);
}

List<double>? _sample(List<_Frame>? keys, double? time) {
  if (time == null || keys == null || keys.isEmpty || time < keys.first.t)
    return null;
  if (time >= keys.last.t) return keys.last.v;
  var lo = 0, hi = keys.length - 1;
  while (hi - lo > 1) {
    final middle = (lo + hi) ~/ 2;
    if (keys[middle].t <= time) {
      lo = middle;
    } else {
      hi = middle;
    }
  }
  final a = keys[lo], b = keys[hi];
  final t = _ease(a.ease, (time - a.t) / (b.t - a.t));
  return List.generate(
    a.v.length,
    (i) => a.v[i] + (b.v[i] - a.v[i]) * t,
    growable: false,
  );
}

double _ease(List<double>? spec, double t) {
  if (spec == null || t <= 0 || t >= 1) return t;
  double bez(double v, double a, double b) =>
      3 * a * (1 - v) * (1 - v) * v + 3 * b * (1 - v) * v * v + v * v * v;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 14; i++) {
    final mid = (lo + hi) / 2;
    if (bez(mid, spec[0], spec[2]) < t) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return bez((lo + hi) / 2, spec[1], spec[3]);
}
