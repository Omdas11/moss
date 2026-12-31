import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:moss/providers/gallery_provider.dart';
import 'package:moss/screens/workbench.dart';
import 'package:moss/services/vault.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Clean sharing exports fresh pixels and leaves source intact', () async {
    final temp = await Directory.systemTemp.createTemp();
    addTearDown(() => temp.delete(recursive: true));
    final photo = img.Image(width: 25, height: 15);
    photo.exif.imageIfd.make = 'Private camera';
    final source = await File('${temp.path}/photo.jpg')
        .writeAsBytes(img.encodeJpg(photo));
    final before = await source.readAsBytes();
    expect(img.decodeJpg(before)!.exif.imageIfd.make, 'Private camera');
    final clean = img.decodeJpg(cleanPhoto((source.path, 90)))!;
    expect(clean.width, 25);
    expect(clean.exif.imageIfd.make, isNull);
    expect(await source.readAsBytes(), before);
  });
  test('Legacy catalog is readable before encrypted migration', () async {
    final temp = await Directory.systemTemp.createTemp();
    addTearDown(() => temp.delete(recursive: true));
    final source = await File('${temp.path}/index')
        .writeAsString('[{"title":"test"}]');
    expect((await Vault.readLocked(source)).single['title'], 'test');
  });
  test('Notes and index are searchable and tags stay unique', () async {
    final gallery = GalleryProvider();
    final asset = AssetEntity(id: '1', typeInt: 1, width: 100, height: 80);
    gallery.assets = [asset];
    for (var i = 0; i < 2; i++) {
      await gallery.annotate([asset], 'tag', 'Assam');
    }
    await gallery.annotate([asset], 'index', 'river boat');
    expect(gallery.notes['1']!['tag'], ['Assam']);
    expect(gallery.search('boat assam'), [asset]);
    expect(gallery.search('mountain'), isEmpty);
  });
}
