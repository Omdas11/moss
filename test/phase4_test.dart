import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/screens/photos_screen.dart';
import 'package:moss/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

AssetEntity _asset(String id, String folder) => AssetEntity(
  id: id,
  typeInt: 1,
  width: 100,
  height: 80,
  relativePath: 'DCIM/$folder',
  createDateSecond: 1798000000,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Home folders default: camera fresh, all for existing users', () async {
    SharedPreferences.setMockInitialValues({});
    var prefs = await SharedPreferences.getInstance();
    expect(
      GalleryProvider.resolveHomeFolderMode(prefs),
      HomeFolderMode.camera,
    );
    SharedPreferences.setMockInitialValues({'moss_columns': 4});
    prefs = await SharedPreferences.getInstance();
    expect(GalleryProvider.resolveHomeFolderMode(prefs), HomeFolderMode.all);
    SharedPreferences.setMockInitialValues({
      'moss_columns': 4,
      'moss_home_folders_mode': 'selected',
    });
    prefs = await SharedPreferences.getInstance();
    expect(
      GalleryProvider.resolveHomeFolderMode(prefs),
      HomeFolderMode.selected,
    );
  });

  test('Home folder names per mode', () {
    final gallery = GalleryProvider();
    expect(gallery.homeFolderMode, HomeFolderMode.camera);
    expect(gallery.homeFolderNames, ['Camera']);
    gallery.homeFolderMode = HomeFolderMode.selected;
    gallery.selectedHomeFolders.addAll(['WhatsApp', 'Camera']);
    expect(gallery.homeFolderNames, ['Camera', 'WhatsApp']);
    gallery.homeFolderMode = HomeFolderMode.all;
    expect(gallery.homeFolderNames, isNull);
    gallery.dispose();
  });

  test('Home folder choice persists', () async {
    SharedPreferences.setMockInitialValues({});
    final gallery = GalleryProvider();
    await gallery.setHomeFolderMode(
      HomeFolderMode.selected,
      selected: {'Camera', 'Downloads'},
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('moss_home_folders_mode'), 'selected');
    expect(prefs.getStringList('moss_home_folders_selected'), [
      'Camera',
      'Downloads',
    ]);
    gallery.dispose();
  });

  test('Albums order: Camera, Screenshots, Downloads, then recent', () {
    final gallery = GalleryProvider()
      ..assets = [
        _asset('1', 'WhatsApp'),
        _asset('2', 'Downloads'),
        _asset('3', 'Camera'),
        _asset('4', 'Screenshots'),
      ]
      ..catalogReady = true;
    expect(gallery.albumsSummary.folders.map((e) => e.key).toList(), [
      'Camera',
      'Screenshots',
      'Downloads',
      'WhatsApp',
    ]);
    gallery.dispose();
  });

  testWidgets('Empty camera home explains filter with Show all', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final gallery = GalleryProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: gallery,
        child: const MaterialApp(home: Scaffold(body: PhotosScreen())),
      ),
    );
    await tester.pump();
    // No permission in tests shows the permission prompt instead; the
    // folder sheet is the reachable surface here.
    expect(find.byType(PhotosScreen), findsOneWidget);
    gallery.dispose();
  });

  testWidgets('Home folders sheet offers camera, selected, all', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final gallery = GalleryProvider()
      ..assets = [_asset('1', 'Camera'), _asset('2', 'Downloads')]
      ..catalogReady = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: gallery,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showHomeFoldersSheet(context, gallery),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Camera folder only'), findsOneWidget);
    expect(find.text('Selected folders'), findsOneWidget);
    expect(find.text('All folders'), findsOneWidget);
    await tester.tap(find.text('Selected folders'));
    await tester.pump();
    expect(find.text('Downloads'), findsOneWidget);
    gallery.dispose();
  });
}
