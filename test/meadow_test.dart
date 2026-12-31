import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/providers/theme_provider.dart';
import 'package:moss/providers/timeline.dart';
import 'package:moss/theme.dart';
import 'package:moss/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gallery extends GalleryProvider {
  @override
  bool get hasPermission => true;
}

final samples = <Uint8List>[];

class _Sample extends AssetEntity {
  _Sample(int i)
    : super(
        id: '$i',
        typeInt: 1,
        width: 400,
        height: 300,
        title: 'Garden $i',
        relativePath: 'Pictures/Trip ${i % 5}',
        createDateSecond: 1798000000 - i * 3600,
      );
  @override
  Future<Uint8List?> thumbnailDataWithOption(
    ThumbnailOption option, {
    PMProgressHandler? progressHandler,
    PMCancelToken? cancelToken,
  }) async => samples[int.parse(id) % samples.length];
}

const capture = bool.fromEnvironment('MOSS_PREVIEW');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (family, path) in [
      ('Manrope', 'assets/fonts/Manrope.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
    for (int i = 0; i < 12; i++) {
      final r = ui.PictureRecorder();
      final canvas = Canvas(r);
      const rect = Rect.fromLTWH(0, 0, 180, 180);
      final paint = Paint();
      final sky = HSLColor.fromAHSL(
        1,
        (i * 39 + 185) % 360,
        .46,
        .68,
      ).toColor();
      final earth = HSLColor.fromAHSL(
        1,
        (i * 29 + 150) % 360,
        .38,
        .21,
      ).toColor();
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [sky, const Color(0xffffdfae)],
      ).createShader(rect);
      canvas.drawRect(rect, paint);
      canvas.drawCircle(
        Offset(32 + 11.0 * i, 48.0 + i % 4 * 9),
        14,
        paint
          ..shader = null
          ..color = const Color(0xfffff4d0),
      );
      for (int j = 0; j < 4; j++) {
        final path = Path()
          ..moveTo(0, 180)
          ..lineTo(0, 92.0 + j * 18)
          ..quadraticBezierTo(46, 20 + 23.0 * j + i * 5, 95, 93.0 + j * 18)
          ..lineTo(154, 38.0 + i * 4 + j * 23)
          ..lineTo(180, 82.0 + j * 24)
          ..lineTo(180, 180)
          ..close();
        canvas.drawPath(
          path,
          paint..color = Color.lerp(sky, earth, .4 + .2 * j)!,
        );
      }
      final pic = r.endRecording();
      final im = await pic.toImage(180, 180);
      samples.add(
        (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List(),
      );
      im.dispose();
      pic.dispose();
    }
  });
  testWidgets(
    'Day and drag selection, scroll handle, settings and tabs on a phone',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final g = _Gallery()
        ..assets = List.generate(480, _Sample.new)
        ..catalogReady = true;
      g.timeline = Timeline(
        count: 480,
        days: {for (int i = 0; i < 40; i++) DateTime(2026, 12, 31 - i): 12},
        read: (a, b) async => g.assets.sublist(a, b),
      );
      final key = GlobalKey();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GalleryProvider>.value(value: g),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: MossThemes.themeFor(
                MossThemes.all.first,
                brightness: Brightness.dark,
              ),
              home: const MainShell(),
            ),
          ),
        ),
      );
      Future<void> settle(String name) async {
        for (int j = 0; j < 5; j++) {
          await t.pump(const Duration(milliseconds: 120));
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        final ex = t.takeException();
        if (ex != null) {
          // ignore: avoid_print
          print('SETTLE $name EXCEPTION: $ex');
          if (ex is FlutterError) {
            // ignore: avoid_print
            print(ex.toStringDeep());
          }
        }
        expect(ex, isNull);
        if (capture)
          await t.runAsync(() async {
            final image =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File('/tmp/moss-$name.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
      }

      await settle('photos');
      expect(find.byType(AssetThumb), findsWidgets);
      await t.tap(find.byType(AssetThumb).first);
      await settle('viewer');
      expect(find.text('Edit'), findsOneWidget);
      await t.tapAt(const Offset(190, 400));
      await settle('hidden');
      expect(find.text('Edit'), findsNothing);
      await t.dragFrom(const Offset(195, 350), const Offset(0, 180));
      await settle('closed');
      expect(find.text('Moss'), findsOneWidget);
      await t.tap(find.text('31 Dec 2026').first);
      await settle('selection');
      expect(g.selected.length, 12);
      await t.tap(find.byTooltip('Clear selection'));
      await t.pump();
      final first = t.getCenter(find.byType(AssetThumb).first);
      final touch = await t.startGesture(first);
      await t.pump(const Duration(milliseconds: 650));
      await touch.moveBy(const Offset(192, 0));
      await t.pump();
      await touch.up();
      await t.pump();
      expect(g.selected.length, 3);
      g.clearSelection();
      await t.pump();
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -390));
      await settle('scrolled');
      expect(find.byIcon(Icons.unfold_more_rounded), findsOneWidget);
      final handle = await t.startGesture(
        t.getCenter(find.byIcon(Icons.unfold_more_rounded)),
      );
      await handle.moveBy(const Offset(0, 40));
      await t.pump();
      await handle.moveBy(const Offset(0, 240));
      await settle('month');
      expect(find.textContaining('December 2026'), findsWidgets);
      await handle.up();
      await t.pump();
      final left = await t.startGesture(const Offset(60, 400), pointer: 101);
      final right = await t.startGesture(const Offset(330, 400), pointer: 102);
      await right.moveBy(const Offset(-4, 0));
      await right.moveBy(const Offset(-90, 0));
      await t.pump();
      await left.up();
      await right.up();
      await settle('pinch');
      expect(g.columns, 5);
      await t.tap(find.text('Albums'));
      await settle('albums');
      await t.tap(find.text('Search'));
      await settle('search');
      await t.tap(find.byTooltip('Settings'));
      await settle('settings');
      await t.pumpWidget(const SizedBox.shrink());
      g.dispose();
    },
  );
}
