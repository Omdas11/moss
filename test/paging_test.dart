import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:moss/main.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/providers/theme_provider.dart';
import 'package:moss/providers/timeline.dart';
import 'package:moss/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

class _Gallery extends GalleryProvider {
  @override
  bool get hasPermission => true;
}

late Directory library;
const diskBenchmark = bool.fromEnvironment('MOSS_DISK_BENCH');
late Uint8List fixture;

class _Photo extends AssetEntity {
  _Photo(int index)
    : super(
        id: '$index',
        typeInt: 1,
        width: 320,
        height: 320,
        createDateSecond: 1700000000,
      );
  @override
  Future<Uint8List?> thumbnailDataWithOption(
    ThumbnailOption option, {
    PMProgressHandler? progressHandler,
    PMCancelToken? cancelToken,
  }) async => diskBenchmark
      ? File('${library.path}/$id.jpg').readAsBytesSync()
      : fixture;
}

List<AssetEntity> range(int a, int b) =>
    List.generate(b - a, (i) => _Photo(a + i));
void main() {
  test(
    'range coalescing, bounded eviction, selective refresh and last page',
    () async {
      var calls = 0;
      Future<List<AssetEntity>> read(int a, int b) async {
        calls++;
        return range(a, b);
      }

      final first = Timeline(count: 10000, read: read, hashes: [1, 2]);
      await Future.wait([first.page(1), first.page(4), first.page(48)]);
      expect(calls, 2);
      final next = Timeline(count: 10000, read: read, hashes: [1, 3])
        ..reuse(first);
      await next.page(1);
      await next.page(48);
      expect(calls, 3);
      for (int i = 0; i < 10000; i += 48) {
        await next.page(i);
        expect(next.residentPages, lessThanOrEqualTo(6));
      }
      expect((await next.page(9999)).last.id, '9999');
      expect(next.resident.length, lessThanOrEqualTo(288));
    },
  );
  testWidgets(
    '10000 photos, visible decoded thumbnails, far jump, selection survives eviction',
    (t) async {
      fixture = img.encodeJpg(
        img.fill(
          img.Image(width: 320, height: 320),
          color: img.ColorRgb8(45, 165, 115),
        ),
      );
      if (diskBenchmark) {
        library = Directory.systemTemp.createTempSync('moss-gallery');
        addTearDown(() => library.deleteSync(recursive: true));
        for (int i = 0; i < 10000; i++) {
          File('${library.path}/$i.jpg').writeAsBytesSync(fixture);
        }
      }
      for (var trial = 0; trial < 5; trial++) {
        imageCache.clear();
        imageCache.clearLiveImages();
        final reads = <int>[];
        final timer = Stopwatch()..start();
        final buckets = <DateTime, int>{};
        if (diskBenchmark) {
          for (final entry in library.listSync()) {
            final day =
                int.parse(entry.uri.pathSegments.last.split('.').first) ~/ 25;
            final date = DateTime(2026, 1, 1 - day);
            buckets[date] = (buckets[date] ?? 0) + 1;
          }
        } else {
          for (var i = 0; i < 400; i++) {
            buckets[DateTime(2026, 1, 1 - i)] = 25;
          }
        }
        final timeline = Timeline(
          count: 10000,
          days: buckets,
          read: (start, end) async {
            reads.add(start);
            return range(start, end);
          },
        );
        final g = _Gallery()..timeline = timeline;
        await t.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<GalleryProvider>.value(value: g),
              ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ],
            child: const MaterialApp(home: MainShell()),
          ),
        );
        final images = find.descendant(
          of: find.byType(AssetThumb),
          matching: find.byType(RawImage),
        );
        bool visible() => images.evaluate().any(
          (e) =>
              (e.widget as RawImage).image != null &&
              t
                  .getRect(find.byElementPredicate((x) => x == e))
                  .overlaps(const Rect.fromLTWH(0, 0, 800, 500)),
        );
        for (int i = 0; i < 100 && !visible(); i++) {
          await t.pump(const Duration(milliseconds: 16));
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(visible(), isTrue);
        await t.pump(const Duration(milliseconds: 16));
        timer.stop();
        expect(reads, [0]);
        debugPrint(
          'THUMB trial=$trial ms=${timer.elapsedMilliseconds} loaded=${timeline.resident.length} bytes=${imageCache.currentSizeBytes}',
        );
        if (trial == 0) {
          g.toggleSelect('0', timeline.resident.first);
          await t.pump();
          final scroll = t
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          expect(scroll.maxScrollExtent, greaterThan(500000));
          for (var j = 1; j <= 9; j++) {
            scroll.jumpTo(scroll.maxScrollExtent * j / 10);
            await t.pump();
            await t.pump();
          }
          expect(reads.last, greaterThan(8000));
          expect(reads.length, lessThan(25));
          expect(timeline.residentPages, lessThanOrEqualTo(6));
          expect(g.selectedAssets.single.id, '0');
          debugPrint(
            'JUMPS starts=$reads cache=${imageCache.currentSizeBytes}',
          );
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(milliseconds: 100));
      }
    },
  );
}
