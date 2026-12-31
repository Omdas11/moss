import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/providers/theme_provider.dart';
import 'package:moss/services/jobs.dart';
import 'package:moss/theme.dart';
import 'package:moss/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('batch planner', () {
    test('splits into batches, never whole library by default', () {
      expect(planBatches(1000, 250), [250, 250, 250, 250]);
      expect(planBatches(320, 250), [250, 70]);
      expect(planBatches(0, 250), isEmpty);
      expect(planBatches(50, 100), [50]);
    });
    test('0 means all in one run, only when explicitly chosen', () {
      expect(planBatches(1000, 0), [1000]);
      expect(kBatchSizes.first, 100);
      expect(batchSizeLabel(0), 'All');
    });
  });

  group('resumable job state', () {
    test('round-trips cursor, hashes and queue', () {
      final job = JobState(
        type: MossJobType.duplicates,
        batchSize: 100,
        cursor: 100,
        total: 640,
        hashes: {'1': 'abc', '2': 'def'},
      );
      final back = JobState.decode(MossJobType.duplicates, job.encode())!;
      expect(back.cursor, 100);
      expect(back.total, 640);
      expect(back.hashes, {'1': 'abc', '2': 'def'});
      expect(back.resumable, isTrue);
      expect(back.progress, closeTo(100 / 640, 0.001));
    });
    test('done or wrong-type state is not resumable', () {
      final done = JobState(type: MossJobType.photoIndex, done: true, cursor: 5);
      expect(done.resumable, isFalse);
      expect(JobState.decode(MossJobType.duplicates, done.encode()), isNull);
      expect(JobState.decode(MossJobType.photoIndex, 'not json'), isNull);
      expect(JobState.decode(MossJobType.photoIndex, null), isNull);
    });
    test('next scheduled run rolls to tomorrow after the time', () {
      final now = DateTime(2026, 12, 31, 16, 0);
      expect(nextRunAt(now, 2, 0), DateTime(2027, 1, 1, 2, 0));
      expect(nextRunAt(now, 18, 30), DateTime(2026, 12, 31, 18, 30));
    });
  });

  group('banner auto-hide', () {
    final applied = DateTime(2026, 12, 31, 16, 0);
    test('shows briefly after applying, then hides', () {
      expect(
        bannerShouldShow(
          filterActive: true,
          appliedAt: applied,
          now: applied.add(const Duration(seconds: 2)),
          dismissed: false,
        ),
        isTrue,
      );
      expect(
        bannerShouldShow(
          filterActive: true,
          appliedAt: applied,
          now: applied.add(const Duration(seconds: 5)),
          dismissed: false,
        ),
        isFalse,
      );
    });
    test('dismissed or inactive filter never shows', () {
      expect(
        bannerShouldShow(
          filterActive: true,
          appliedAt: applied,
          now: applied,
          dismissed: true,
        ),
        isFalse,
      );
      expect(
        bannerShouldShow(
          filterActive: false,
          appliedAt: applied,
          now: applied,
          dismissed: false,
        ),
        isFalse,
      );
    });
  });

  group('month grouping', () {
    test('groups by year, newest first, keeps counts', () {
      final grouped = groupMonthsByYear([
        const MapEntry((2025, 12), 4),
        const MapEntry((2026, 1), 9),
        const MapEntry((2026, 12), 2),
        const MapEntry((2026, 6), 7),
      ]);
      expect(grouped.keys.toList(), [2026, 2025]);
      expect(grouped[2026]!.map((e) => e.key.$2).toList(), [12, 6, 1]);
      expect(grouped[2026]!.first.value, 2);
    });
  });

  group('memories matching', () {
    final today = DateTime(2026, 12, 31);
    test('exact date in earlier years only', () {
      final items = [
        DateTime(2025, 12, 31),
        DateTime(2024, 12, 31),
        DateTime(2026, 12, 31),
        DateTime(2025, 12, 30),
      ];
      final matched = matchMemories(items, (d) => d, today: today);
      expect(matched.exact, [DateTime(2025, 12, 31), DateTime(2024, 12, 31)]);
      expect(matched.nearby, isEmpty);
    });
    test('nearby days only when no exact match', () {
      final items = [DateTime(2025, 12, 29), DateTime(2023, 1, 2)];
      final matched = matchMemories(items, (d) => d, today: today);
      expect(matched.exact, isEmpty);
      expect(matched.nearby.length, 2);
    });
    test('years-ago labels', () {
      expect(yearsAgoLabel(2025, 2026), '1 year ago');
      expect(yearsAgoLabel(2022, 2026), '4 years ago');
    });
  });

  group('app lock timeout', () {
    test('immediately relocks, picker grace excepted', () {
      expect(
        shouldRelock(
          enabled: true,
          awayFor: const Duration(seconds: 30),
          timeoutMinutes: 0,
        ),
        isTrue,
      );
      expect(
        shouldRelock(
          enabled: true,
          awayFor: const Duration(seconds: 5),
          timeoutMinutes: 0,
          externalFlow: true,
        ),
        isFalse,
      );
    });
    test('timeout windows', () {
      expect(
        shouldRelock(
          enabled: true,
          awayFor: const Duration(seconds: 30),
          timeoutMinutes: 1,
        ),
        isFalse,
      );
      expect(
        shouldRelock(
          enabled: true,
          awayFor: const Duration(minutes: 6),
          timeoutMinutes: 5,
        ),
        isTrue,
      );
      expect(
        shouldRelock(
          enabled: false,
          awayFor: const Duration(hours: 2),
          timeoutMinutes: 0,
        ),
        isFalse,
      );
    });
  });

  group('notification gate', () {
    test('needs toggle on and permission granted', () {
      expect(
        notificationAllowed(toggleOn: true, permissionGranted: true),
        isTrue,
      );
      expect(
        notificationAllowed(toggleOn: false, permissionGranted: true),
        isFalse,
      );
      expect(
        notificationAllowed(toggleOn: true, permissionGranted: false),
        isFalse,
      );
    });
  });

  group('moss background artwork', () {
    test('asset mapping per theme id, unknown falls back to emerald', () {
      expect(mossBackgroundAsset('emerald'),
          'assets/backgrounds/moss-bg-emerald.webp');
      expect(mossBackgroundAsset('stone'),
          'assets/backgrounds/moss-bg-stone.webp');
      expect(mossBackgroundAsset('ocean'),
          'assets/backgrounds/moss-bg-ocean.webp');
      expect(mossBackgroundAsset('dusk'),
          'assets/backgrounds/moss-bg-dusk.webp');
      expect(mossBackgroundAsset('sand'),
          'assets/backgrounds/moss-bg-sand.webp');
      expect(mossBackgroundAsset('forest'),
          'assets/backgrounds/moss-bg-emerald.webp');
    });

    test('toggle defaults on and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final tp = ThemeProvider();
      await tp.load();
      expect(tp.mossBackground, isTrue);
      await tp.setMossBackground(false);
      final tp2 = ThemeProvider();
      await tp2.load();
      expect(tp2.mossBackground, isFalse);
    });

    testWidgets('backdrop shows artwork when on, plain when off',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tp = ThemeProvider();
      await tp.load();
      Widget app() => ChangeNotifierProvider.value(
            value: tp,
            child: const MaterialApp(home: MossBackdrop()),
          );
      await tester.pumpWidget(app());
      expect(find.byType(Image), findsOneWidget);
      await tp.setMossBackground(false);
      await tester.pump();
      expect(find.byType(Image), findsNothing);
    });

    test('viewer background stays pure black (no artwork)', () {
      expect(MossStyle.viewerBackground, Colors.black);
    });
  });
}
