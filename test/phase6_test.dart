import 'package:flutter_test/flutter_test.dart';
import 'package:moss/services/diagnostics.dart';
import 'package:moss/theme.dart';

void main() {
  group('startup failure isolation (2.4.1 crash-on-open regression)', () {
    test('a failing optional startup step does not throw', () async {
      var ran = false;
      await guardStartupStep('boom', () async {
        ran = true;
        throw StateError('simulated background import failure');
      });
      expect(ran, isTrue);
    });

    test('later startup steps still run after an earlier failure', () async {
      final order = <String>[];
      await guardStartupStep('first', () async {
        order.add('first');
        throw Exception('nope');
      });
      await guardStartupStep('second', () async => order.add('second'));
      expect(order, ['first', 'second']);
    });

    test('version is the crash-fix build', () {
      expect(kMossVersion, '2.4.2');
      expect(kMossBuild, 10);
    });
  });

  group('backdrop asset mapping stays total', () {
    test('every theme id and unknown ids map to a bundled asset', () {
      for (final id in ['emerald', 'stone', 'ocean', 'dusk', 'sand', 'x']) {
        expect(mossBackgroundAsset(id), startsWith('assets/backgrounds/'));
        expect(mossBackgroundAsset(id), endsWith('.webp'));
      }
    });
  });
}
