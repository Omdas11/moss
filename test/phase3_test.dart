import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/screens/tools_screen.dart';
import 'package:moss/screens/workbench.dart';
import 'package:moss/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

AssetEntity _asset(String id, int typeInt) => AssetEntity(
  id: id,
  typeInt: typeInt,
  width: 100,
  height: 80,
  relativePath: 'DCIM/Camera',
  createDateSecond: 1798000000,
);

Widget _wrap(GalleryProvider gallery, Widget child) =>
    ChangeNotifierProvider.value(
      value: gallery,
      child: MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  test('Selection tools only include valid actions (Phase 3)', () {
    final photo = _asset('1', 1);
    final video = _asset('2', 2);
    final photoTools = selectionTools([photo]).map((t) => t.action).toList();
    expect(photoTools, contains('Compress photos'));
    expect(photoTools, isNot(contains('Trim or mute video')));
    final videoTools = selectionTools([video]).map((t) => t.action).toList();
    expect(videoTools, contains('Trim or mute video'));
    expect(videoTools, isNot(contains('Compress photos')));
    expect(videoTools, isNot(contains('Safe Show')));
    // Every action belongs to one of the three More-sheet groups.
    for (final t in selectionTools([photo, video])) {
      expect(['Organise', 'Create', 'Private'], contains(t.group));
    }
  });

  testWidgets('Tools tab renders grouped cards (Phase 3)', (tester) async {
    final gallery = GalleryProvider();
    await tester.pumpWidget(_wrap(gallery, const ToolsScreen()));
    await tester.pump();
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Clean up'), findsOneWidget);
    expect(find.text('Duplicates & similar'), findsOneWidget);
    expect(find.text('Trash'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Index text and objects'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Organise'), findsOneWidget);
    expect(find.text('Index text and objects'), findsOneWidget);
    gallery.dispose();
  });

  testWidgets('Tool card opens picker with Done (n) (Phase 3)', (
    tester,
  ) async {
    final gallery = GalleryProvider()
      ..assets = [_asset('1', 1), _asset('2', 1)]
      ..catalogReady = true;
    await tester.pumpWidget(_wrap(gallery, const ToolsScreen()));
    await tester.pump();
    await tester.tap(find.text('Compress'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Done (0)'), findsOneWidget);
    expect(
      find.textContaining('Originals are not changed'),
      findsOneWidget,
    );
    await tester.tap(find.byType(AssetThumb).first);
    await tester.pump();
    expect(find.text('Done (1)'), findsOneWidget);
    gallery.dispose();
  });

  testWidgets('More sheet is one grouped level, no Tools entry (Phase 3)', (
    tester,
  ) async {
    final gallery = GalleryProvider();
    final photo = _asset('1', 1);
    gallery.toggleSelect(photo.id, photo);
    await tester.pumpWidget(
      _wrap(gallery, const Align(
        alignment: Alignment.bottomCenter,
        child: SelectionActionBar(),
      )),
    );
    await tester.pump();
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Organise'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Tools'), findsNothing);
    expect(find.text('Compress photos'), findsOneWidget);
    expect(find.text('Trim or mute video'), findsNothing);
    gallery.dispose();
  });
}
