import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:boopify/boopify.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// Deliberately simple geometry makes mask/clip/blending assertions exact.
Map<String, dynamic> _fixture() {
  final scene = {
    'size': 24,
    'nodes': [
      {
        'cmd': 'MLLLZ',
        'p': [3, 3, 21, 3, 21, 21, 3, 21],
        'fill': 'ink',
      },
    ],
  };
  final action = {
    'size': 24,
    'nodes': [
      {
        'children': scene['nodes'],
        'frames': [
          {
            't': 0,
            'v': [1, 0, 0, 1, 0, 0, 1, 0],
          },
          {
            't': 1000,
            'v': [0.5, 0, 0, 0.5, 6, 6, 1, 0],
          },
        ],
      },
    ],
  };
  return {
    'schema': 1,
    'slug': 'test-icon',
    'sound': base64Encode([1, 2, 3]),
    'styles': {
      for (final style in [
        'outline',
        'solid',
        'duotone',
        'tonal',
        'glass',
        'color-glass',
        'enamel',
        'pocket-ink',
        'chums',
      ])
        style: {
          'duration': 1000,
          'light': action,
          'rest': scene,
          'gestures': {
            'pending': [
              {
                't': 0,
                'v': [0, 0, 0, 0, 1, 1],
              },
              {
                't': 500,
                'v': [1, 0, 0, 0, 1, 1],
              },
              {
                't': 1000,
                'v': [0, 0, 0, 0, 1, 1],
              },
            ],
            'success': [
              {
                't': 0,
                'v': [0, 0, 0, 0, 1, 1],
              },
              {
                't': 600,
                'v': [.6, 9, 0, 0, 1, 1],
              },
            ],
            'error': [
              {
                't': 0,
                'v': [0, 0, 0, 0, 1, 1],
              },
              {
                't': 700,
                'v': [.4, -11, 0, 0, 1, 1],
              },
            ],
          },
        },
    },
  };
}

class _Bundle extends CachingAssetBundle {
  _Bundle(this.json, {this.packageOnly = false});
  final Map<String, dynamic> json;
  final bool packageOnly;
  final loads = <String>[];
  @override
  Future<ByteData> load(String key) async {
    loads.add(key);
    if (packageOnly && !key.startsWith('packages/boopify/'))
      throw FlutterError('Host asset absent');
    if (key.endsWith('result-success.wav'))
      return ByteData.sublistView(Uint8List.fromList([4, 5, 6]));
    if (key.endsWith('result-error.wav'))
      return ByteData.sublistView(Uint8List.fromList([7, 8, 9]));
    if (!key.endsWith('test-icon.bop'))
      throw FlutterError('Unknown fixture $key');
    return ByteData.sublistView(
      Uint8List.fromList(utf8.encode(jsonEncode(json))),
    );
  }
}

const _boundary = ValueKey('pixels');
Widget _host(
  Widget icon, {
  AssetBundle? bundle,
  bool reduced = false,
  Brightness brightness = Brightness.light,
}) {
  Widget child = MediaQuery(
    data: MediaQueryData(
      disableAnimations: reduced,
      platformBrightness: brightness,
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(key: _boundary, child: icon),
      ),
    ),
  );
  if (bundle != null) child = DefaultAssetBundle(bundle: bundle, child: child);
  return child;
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

List<int> _at(Uint8List pixels, int x, int y, [int width = 100]) =>
    pixels.sublist((y * width + x) * 4, (y * width + x) * 4 + 4);
Future<void> _load(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.pump();
}

void main() {
  testWidgets(
    'host assets cache, tap returns to rest, playKey replays, manual stays idle',
    (tester) async {
      final bundle = _Bundle(_fixture());
      Widget icon({int playKey = 0, BopTrigger trigger = BopTrigger.tap}) =>
          _host(
            BopIcon('test-icon', size: 100, playKey: playKey, trigger: trigger),
            bundle: bundle,
          );
      await _load(tester, icon());
      final rest = await _pixels(tester);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.tap(find.byType(BopIcon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(await _pixels(tester), isNot(orderedEquals(rest)));
      await tester.pumpAndSettle();
      expect(await _pixels(tester), orderedEquals(rest));
      expect(tester.binding.transientCallbackCount, 0);
      await _load(tester, icon(trigger: BopTrigger.manual));
      await tester.tap(find.byType(BopIcon));
      await tester.pump(const Duration(milliseconds: 500));
      expect(await _pixels(tester), orderedEquals(rest));
      await _load(tester, icon(playKey: 1, trigger: BopTrigger.manual));
      await tester.pump(const Duration(milliseconds: 500));
      expect(await _pixels(tester), isNot(orderedEquals(rest)));
      await tester.pumpAndSettle();
      expect(bundle.loads, ['assets/boopify/test-icon.bop']);
    },
  );

  testWidgets(
    'appear, controlled states, reduced motion, explicit progress and disposal',
    (tester) async {
      final bundle = _Bundle(_fixture());
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100, trigger: BopTrigger.appear),
          bundle: bundle,
        ),
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpAndSettle();
      final rest = await _pixels(tester);
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100, state: BopState.action),
          bundle: bundle,
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final half = await _pixels(tester);
      expect(half, isNot(orderedEquals(rest)));
      await tester.pumpAndSettle();
      expect(await _pixels(tester), orderedEquals(rest));
      await tester.tap(find.byType(BopIcon));
      await tester.pump(const Duration(milliseconds: 500));
      expect(await _pixels(tester), orderedEquals(rest));
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100, progress: 0.5),
          bundle: bundle,
          reduced: true,
        ),
      );
      expect(await _pixels(tester), orderedEquals(half));
      expect(tester.binding.transientCallbackCount, 0);
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100, state: BopState.pending),
          bundle: bundle,
          reduced: true,
        ),
      );
      final still = await _pixels(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(await _pixels(tester), orderedEquals(still));
      expect(tester.binding.transientCallbackCount, 0);
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100, state: BopState.pending),
          bundle: bundle,
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(await _pixels(tester), isNot(orderedEquals(still)));
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'intrinsic outcome poses, pinned playback, accessible labels and default dark ink',
    (tester) async {
      final bundle = _Bundle(_fixture());
      final semantics = tester.ensureSemantics();
      await _load(
        tester,
        _host(
          const BopIcon(
            'test-icon',
            size: 100,
            state: BopState.success,
            progress: 0.1,
            label: 'Saved',
          ),
          bundle: bundle,
        ),
      );
      final pixels = await _pixels(tester);
      // The result moves the original ink to the right and shrinks the square.
      expect(_at(pixels, 77, 63), [32, 32, 35, 255]);
      expect(_at(pixels, 16, 50)[3], 0);
      expect(_at(pixels, 50, 20)[3], 0);
      expect(
        tester.getSemantics(find.byType(BopIcon)),
        matchesSemantics(
          label: 'Saved',
          value: 'success',
          isImage: true,
          textDirection: TextDirection.ltr,
        ),
      );
      expect(tester.binding.transientCallbackCount, 0);
      await _load(
        tester,
        _host(
          const BopIcon(
            'test-icon',
            size: 100,
            state: BopState.error,
            motion: false,
          ),
          bundle: bundle,
        ),
      );
      final failure = await _pixels(tester);
      expect(_at(failure, 77, 63)[3], 0);
      expect(_at(failure, 16, 50), [32, 32, 35, 255]);
      expect(find.bySemanticsLabel('Saved'), findsNothing);
      await _load(
        tester,
        _host(
          const BopIcon('test-icon', size: 100),
          bundle: bundle,
          brightness: Brightness.dark,
        ),
      );
      expect(_at(await _pixels(tester), 50, 50), [0xf6, 0xf6, 0xf8, 0xff]);
      semantics.dispose();
    },
  );

  testWidgets('package asset fallback and inherited icon color', (
    tester,
  ) async {
    final bundle = _Bundle(_fixture(), packageOnly: true);
    await _load(
      tester,
      _host(
        const IconTheme(
          data: IconThemeData(color: Color(0xff123456)),
          child: BopIcon('test-icon', size: 100),
        ),
        bundle: bundle,
      ),
    );
    expect(_at(await _pixels(tester), 50, 50), [0x12, 0x34, 0x56, 0xff]);
    expect(bundle.loads, [
      'assets/boopify/test-icon.bop',
      'packages/boopify/assets/boopify/test-icon.bop',
    ]);
  });

  testWidgets(
    'isolated erase, tonal replacement, local clipping and whole-node alpha',
    (tester) async {
      final json = _fixture();
      final scene = {
        'size': 100,
        'nodes': [
          {
            'isolate': true,
            'alpha': 0.8,
            'children': [
              {
                'cmd': 'MLLLZ',
                'p': [0, 0, 100, 0, 100, 100, 0, 100],
                'fill': 'ink',
              },
              {
                'cmd': 'MLLLZ',
                'p': [20, 20, 40, 20, 40, 40, 20, 40],
                'fill': 'cut',
              },
              {
                'cmd': 'MLLLZ',
                'p': [60, 20, 80, 20, 80, 40, 60, 40],
                'fill': 'half',
              },
              {
                'clip': [20, 60, 20, 20],
                'children': [
                  {
                    'cmd': 'MLLLZ',
                    'p': [0, 50, 100, 50, 100, 100, 0, 100],
                    'fill': 'cut',
                  },
                ],
              },
            ],
          },
        ],
      };
      (json['styles'] as Map)['outline']['rest'] = scene;
      await _load(
        tester,
        _host(const BopIcon('test-icon', size: 100), bundle: _Bundle(json)),
      );
      final pixels = await _pixels(tester);
      expect(_at(pixels, 10, 10).last, 204);
      expect(_at(pixels, 30, 30).last, 0);
      expect(_at(pixels, 70, 30).last, closeTo(106, 1));
      expect(_at(pixels, 30, 70).last, 0);
      expect(_at(pixels, 50, 70).last, 204);
    },
  );

  testWidgets('safe slugs are enforced before attempting asset reads', (
    tester,
  ) async {
    final bundle = _Bundle(_fixture());
    await tester.pumpWidget(_host(const BopIcon('../private'), bundle: bundle));
    expect(tester.takeException(), isArgumentError);
    expect(bundle.loads, isEmpty);
  });

  testWidgets(
    'sound is opt-in, event-driven, uses status cues, and disposes its player',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      final disposed = await tester.runAsync(() async => Completer<void>());
      final channels = <String>{
        'xyz.luan/audioplayers.global',
        'xyz.luan/audioplayers.global/events',
        'xyz.luan/audioplayers',
      };
      for (final channel in channels) {
        messenger.setMockMethodCallHandler(
          MethodChannel(channel),
          (_) async => null,
        );
      }
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (call) async {
          calls.add(call);
          final args = call.arguments as Map;
          final channel = 'xyz.luan/audioplayers/events/${args['playerId']}';
          if (call.method == 'create') {
            channels.add(channel);
            messenger.setMockMethodCallHandler(
              MethodChannel(channel),
              (_) async => null,
            );
          }
          if (call.method == 'setSourceBytes') {
            final received = Completer<void>();
            messenger.handlePlatformMessage(
              channel,
              const StandardMethodCodec().encodeSuccessEnvelope({
                'event': 'audio.onPrepared',
                'value': true,
              }),
              (_) => received.complete(),
            );
            await received.future;
          }
          if (call.method == 'getCurrentPosition') return 0;
          if (call.method == 'dispose') disposed!.complete();
          return null;
        },
      );
      addTearDown(() {
        for (final channel in channels) {
          messenger.setMockMethodCallHandler(MethodChannel(channel), null);
        }
      });
      final bundle = _Bundle(_fixture());
      Future<void> show({
        int playKey = 0,
        BopState? state,
        double? progress,
        Color? color,
      }) async {
        await _load(
          tester,
          _host(
            BopIcon(
              'test-icon',
              size: 100,
              trigger: BopTrigger.manual,
              playKey: playKey,
              state: state,
              progress: progress,
              color: color,
              sound: true,
              volume: 0.3,
            ),
            bundle: bundle,
          ),
        );
        // Drain the plugin's source/prepared/resume microtasks without a device.
        for (var i = 0; i < 12; i++) {
          await tester.pump();
        }
      }

      List<MethodCall> sources() =>
          calls.where((c) => c.method == 'setSourceBytes').toList();
      await show();
      expect(calls, isEmpty);
      await show(playKey: 1);
      expect(sources(), hasLength(1));
      expect((sources().last.arguments as Map)['bytes'], [1, 2, 3]);
      expect(
        (calls.firstWhere((c) => c.method == 'setVolume').arguments
            as Map)['volume'],
        0.3,
      );
      await show(playKey: 1, color: const Color(0xff123456));
      expect(sources(), hasLength(1));
      await show(playKey: 1, state: BopState.pending);
      expect(sources(), hasLength(1));
      await show(playKey: 1, state: BopState.success);
      expect((sources().last.arguments as Map)['bytes'], [4, 5, 6]);
      await show(playKey: 1, state: BopState.error);
      expect((sources().last.arguments as Map)['bytes'], [7, 8, 9]);
      expect(sources(), hasLength(3));
      await show(playKey: 2, state: BopState.error);
      expect(sources(), hasLength(4));
      await show(playKey: 3, state: BopState.action, progress: 0.5);
      expect(sources(), hasLength(4));
      await tester.pumpWidget(const SizedBox());
      // Flush release and stop messages on the widget test clock first.
      await tester.pumpAndSettle();
      // Platform stream cancellation completes outside the fake frame clock.
      await tester.runAsync(
        () => disposed!.future.timeout(const Duration(seconds: 2)),
      );
      expect(calls.where((c) => c.method == 'dispose'), hasLength(1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'all installed catalog styles render; write representative native gallery',
    (tester) async {
      final files =
          Directory('assets/boopify')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.bop'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      expect(
        files.length,
        equals(100),
        reason: 'Stage the compiled free catalog before testing.',
      );
      final bySlug = <String, ByteData>{
        for (final file in files)
          file.uri.pathSegments.last: ByteData.sublistView(
            file.readAsBytesSync(),
          ),
      };
      final bundle = _CatalogBundle(bySlug);
      for (final file in files) {
        final slug = file.uri.pathSegments.last.replaceAll('.bop', '');
        await _load(
          tester,
          _host(
            Wrap(
              children: [
                for (final style in BopStyle.values)
                  BopIcon(slug, style: style, size: 64, progress: 0.47),
              ],
            ),
            bundle: bundle,
          ),
        );
        expect(tester.takeException(), isNull, reason: slug);
      }
      await tester.binding.setSurfaceSize(const Size(1080, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget gallery(bool dark) => _host(
        ColoredBox(
          color: Color(dark ? 0xff1a1920 : 0xfffaf9f6),
          child: SizedBox(
            width: 1080,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final slug in [
                  'heart',
                  'receipt',
                  'ticket',
                  'camera',
                  'file',
                  'share-nodes',
                  'bank-transfer',
                  'visibility',
                ])
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final style in BopStyle.values)
                        Padding(
                          padding: const EdgeInsets.all(7),
                          child: BopIcon(
                            slug,
                            size: 92,
                            style: style,
                            dark: dark,
                            progress: 0.38,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        bundle: bundle,
      );
      for (final dark in [false, true]) {
        await _load(tester, gallery(dark));
        final directory = Platform.environment['BOOPIFY_QA_OUTPUT'];
        if (directory != null) {
          await tester.runAsync(() async {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(_boundary),
            );
            final image = await boundary.toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(directory).create(recursive: true);
            await File(
              '$directory/flutter-${dark ? 'dark' : 'light'}.png',
            ).writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
}

class _CatalogBundle extends CachingAssetBundle {
  _CatalogBundle(this.data);
  final Map<String, ByteData> data;
  @override
  Future<ByteData> load(String key) async =>
      data[key.split('/').last] ?? (throw FlutterError('Missing $key'));
}
