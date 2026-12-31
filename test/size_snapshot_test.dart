import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/providers/theme_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

class _Gallery extends GalleryProvider {
  @override
  bool get hasPermission => true;
}

class _Probe extends AssetEntity {
  _Probe(int i)
    : super(
        id: '$i',
        typeInt: 1,
        width: 32,
        height: 32,
        createDateSecond: 1700000000,
      );
  static int calls = 0;
  @override
  Future<File?> loadFile({
    bool isOrigin = true,
    bool withSubtype = false,
    dynamic progressHandler,
    dynamic cancelToken,
    dynamic darwinFileType,
  }) async {
    calls++;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('moss.storage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late int queries;
  setUp(() {
    _Probe.calls = 0;
    queries = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getFreeSpace') return 500;
      expect(call.method, 'getMediaSizes');
      queries++;
      return {'0': 100, '1': 200, '2': 200, 'outside': 123};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  testWidgets(
    'Grid and scrolling issue no size requests, Settings loads no sizes',
    (t) async {
      final g = _Gallery()..assets = List.generate(10000, _Probe.new);
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GalleryProvider>.value(value: g),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ],
          child: const MaterialApp(home: MainShell()),
        ),
      );
      await t.pump();
      expect(find.textContaining('Scanning sizes'), findsNothing);
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -600));
      await t.pump(const Duration(milliseconds: 400));
      expect(queries, 0);
      expect(_Probe.calls, 0);
      // Header hides on scroll down (Phase 4); scroll back up to reveal.
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, 600));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byTooltip('Settings'));
      await t.pump();
      await t.pump();
      // Storage moved to Tools (Phase 4): Settings issues no size query.
      expect(queries, 0);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(milliseconds: 10));
      expect(_Probe.calls, 0);
    },
  );
  test(
    'Concurrent calls, sorting, filtering and scan reuse one snapshot',
    () async {
      final g = _Gallery()..assets = List.generate(4, _Probe.new);
      g.setSort(SortMode.sizeLarge);
      g.setMinSize(150);
      await g.ensureSizes();
      expect(g.filteredAssets.map((a) => a.id), unorderedEquals(['1', '2']));
      expect(g.totalKnownBytes, 500);
      expect(g.knownSizeCount, 3);
      expect(_Probe.calls, 0);
      await g.scanDuplicates();
      expect(_Probe.calls, 2);
      expect(queries, 1);
    },
  );
  test('Failed query retries, empty snapshot is cached', () async {
    final g = _Gallery();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (++queries == 1) throw PlatformException(code: 'UNAVAILABLE');
      return <String, int>{};
    });
    await g.ensureSizes();
    expect(g.sizesUnavailable, isTrue);
    await g.ensureSizes();
    await g.ensureSizes();
    expect(queries, 2);
    expect(g.sizesComplete, isTrue);
  });
  test('Stop while waiting for metadata prevents opening candidates', () async {
    final g = _Gallery()..assets = List.generate(3, _Probe.new);
    final pending = Completer<Map<String, int>>();
    messenger.setMockMethodCallHandler(channel, (_) => pending.future);
    final scan = g.scanDuplicates();
    g.stopScan();
    pending.complete({'1': 7, '2': 7});
    await scan;
    expect(_Probe.calls, 0);
    expect(g.scanStatus, contains('Stopped'));
  });
}
