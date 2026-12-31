import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/providers/gallery_provider.dart';
import 'package:photo_manager/photo_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Cancel a single batch request without losing selection or favourites',
    () async {
      const channel = MethodChannel('com.fluttercandies/photo_manager');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final requests = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        requests.add(call);
        return <String>[];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final g = GalleryProvider();
      g.assets = List.generate(
        3,
        (i) => AssetEntity(id: '$i', typeInt: 1, width: 200, height: 200),
      );
      g.favourites.add('1');
      for (final item in g.assets) {
        g.toggleSelect(item.id, item);
      }
      expect(await g.deletePermanently(g.selectedAssets), 0);
      expect(requests.single.method, 'deleteWithIds');
      expect(requests.single.arguments['ids'], ['0', '1', '2']);
      expect(g.assets.length, 3);
      expect(g.selectedAssets.length, 3);
      expect(g.favourites, contains('1'));
      g.dispose();
    },
  );
}
