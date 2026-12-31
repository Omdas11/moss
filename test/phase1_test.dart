import 'package:flutter_test/flutter_test.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:photo_manager/photo_manager.dart';

void main() {
  test('Catalog stays cached across tab switches (Phase 1)', () {
    final gallery = GalleryProvider();
    final asset = AssetEntity(
      id: '1',
      typeInt: 1,
      width: 100,
      height: 80,
      relativePath: 'DCIM/Camera',
      createDateSecond: 1798000000,
    );
    gallery.assets = [asset];
    gallery.catalogReady = true;
    // Returning to Photos must not drop the catalog.
    gallery.needCatalog(false);
    expect(gallery.catalogReady, isTrue);
    expect(gallery.assets, [asset]);
    // Coming back to Albums/Search reuses it (no reload without a
    // media change, so no spinner after first load).
    gallery.needCatalog(true);
    expect(gallery.assets, [asset]);
    gallery.dispose();
  });

  test('Albums summary is computed once and cached (Phase 1)', () {
    final gallery = GalleryProvider();
    gallery.assets = [
      AssetEntity(
        id: '1',
        typeInt: 2,
        width: 100,
        height: 80,
        relativePath: 'DCIM/Camera',
        createDateSecond: 1798000000,
      ),
      AssetEntity(
        id: '2',
        typeInt: 1,
        width: 100,
        height: 80,
        title: 'Screenshot_1',
        relativePath: 'Pictures/Screenshots',
        createDateSecond: 1798000000,
      ),
    ];
    final first = gallery.albumsSummary;
    expect(first.videos, 1);
    expect(first.screenshots, 1);
    expect(first.folders.length, 2);
    expect(first.months.length, 1);
    expect(identical(first, gallery.albumsSummary), isTrue);
    gallery.dispose();
  });
}
