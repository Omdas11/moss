import 'dart:convert';

import 'package:flutter/services.dart';

/// Batch planning, resumable job state, scheduling and the small pure
/// policies behind the 2.4.1 polish items (banner auto-hide, month
/// grouping, memories matching, app-lock timeout, notification gate).
/// Everything here is unit-testable without a device.

enum MossJobType { duplicates, photoIndex }

extension MossJobTypeLabel on MossJobType {
  String get label => switch (this) {
    MossJobType.duplicates => 'Duplicate scan',
    MossJobType.photoIndex => 'Index text and objects',
  };

  /// Stable wire/persistence name (native worker expects 'index').
  String get wireName => switch (this) {
    MossJobType.duplicates => 'duplicates',
    MossJobType.photoIndex => 'index',
  };
}

/// Batch sizes offered in the UI. 0 means "all remaining in one run" and
/// is never the default: whole-library jobs can heat or crash a phone.
const kBatchSizes = [100, 250, 500, 0];

String batchSizeLabel(int n) => n == 0 ? 'All' : '$n';

/// Splits [total] items into batch sizes of at most [batchSize]
/// (0 = one batch with everything).
List<int> planBatches(int total, int batchSize) {
  if (total <= 0) return const [];
  if (batchSize <= 0) return [total];
  final plan = <int>[];
  var left = total;
  while (left > 0) {
    final n = left < batchSize ? left : batchSize;
    plan.add(n);
    left -= n;
  }
  return plan;
}

/// Persisted, resumable state for one batch job. Saved after every
/// batch (and every item for hashing) so closing or crashing the app
/// resumes instead of restarting from zero.
class JobState {
  JobState({
    required this.type,
    this.batchSize = 250,
    this.cursor = 0,
    this.total = 0,
    this.done = false,
    this.paused = false,
    Map<String, String>? hashes,
    Set<String>? processedIds,
    List<String>? queueIds,
    this.updatedAt = 0,
  }) : hashes = hashes ?? {},
       processedIds = processedIds ?? {},
       queueIds = queueIds ?? [];

  final MossJobType type;

  /// Items per run; 0 = all remaining.
  int batchSize;

  /// Index into the deterministic candidate list already processed.
  int cursor;
  int total;
  bool done;
  bool paused;

  /// Duplicate scan: asset id -> sha256 hex, for candidates hashed so far.
  final Map<String, String> hashes;

  /// Index job: asset ids already indexed in this job.
  final Set<String> processedIds;

  /// Index job over a user selection: the ids to process, in order.
  /// Empty means "all unindexed images in the catalog".
  final List<String> queueIds;

  int updatedAt;

  bool get resumable => !done && (cursor > 0 || processedIds.isNotEmpty);
  double get progress =>
      total <= 0 ? 0 : (cursor / total).clamp(0.0, 1.0).toDouble();

  String encode() => jsonEncode({
    'type': type.wireName,
    'batchSize': batchSize,
    'cursor': cursor,
    'total': total,
    'done': done,
    'paused': paused,
    'hashes': hashes,
    'processedIds': processedIds.toList(),
    'queueIds': queueIds,
    'updatedAt': updatedAt,
  });

  static JobState? decode(MossJobType type, String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['type'] != type.wireName) return null;
      return JobState(
        type: type,
        batchSize: j['batchSize'] as int? ?? 250,
        cursor: j['cursor'] as int? ?? 0,
        total: j['total'] as int? ?? 0,
        done: j['done'] as bool? ?? false,
        paused: j['paused'] as bool? ?? false,
        hashes: Map<String, String>.from(j['hashes'] as Map? ?? {}),
        processedIds: Set<String>.from(j['processedIds'] as List? ?? []),
        queueIds: List<String>.from(j['queueIds'] as List? ?? []),
        updatedAt: j['updatedAt'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Next occurrence of [hour]:[minute] strictly after [now], for the
/// scheduled background run. WorkManager treats this as an earliest
/// start, not an exact alarm (no SCHEDULE_EXACT_ALARM permission).
DateTime nextRunAt(DateTime now, int hour, int minute) {
  var t = DateTime(now.year, now.month, now.day, hour, minute);
  if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
  return t;
}

/// Native scheduling bridge (Android WorkManager in MossJobWorker).
/// Scheduling is inexact by design: Android may defer for Doze,
/// charging/idle constraints and battery policy.
class MossJobScheduler {
  static const _channel = MethodChannel('moss.jobs');

  static Future<bool> schedule({
    required MossJobType type,
    required DateTime at,
    required int batchSize,
    required bool chargingOnly,
    required bool idleOnly,
    required bool notify,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('schedule', {
            'type': type.wireName,
            'atMillis': at.millisecondsSinceEpoch,
            'batchSize': batchSize,
            'chargingOnly': chargingOnly,
            'idleOnly': idleOnly,
            'notify': notify,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancel(MossJobType type) async {
    try {
      await _channel.invokeMethod('cancel', {'type': type.wireName});
    } catch (_) {}
  }

  /// Results written by background runs since last launch:
  /// {'index': {id: text}, 'duplicates': [[ids], ...]} or null.
  /// Consuming clears the native result files.
  static Future<Map<String, dynamic>?> consumeResults() async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>(
        'consumeResults',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Home-folder banner: visible briefly after the filter is applied or
/// changed, then it collapses. The filter icon badge stays as the
/// persistent indicator. Pure decision logic for tests.
bool bannerShouldShow({
  required bool filterActive,
  required DateTime? appliedAt,
  required DateTime now,
  required bool dismissed,
  Duration visibleFor = const Duration(seconds: 4),
}) {
  if (!filterActive || dismissed || appliedAt == null) return false;
  return now.difference(appliedAt) < visibleFor;
}

/// Groups (year, month) -> count entries by year, newest year first,
/// months newest first inside a year. For the Search month grid.
Map<int, List<MapEntry<(int, int), int>>> groupMonthsByYear(
  List<MapEntry<(int, int), int>> months,
) {
  final years = <int, List<MapEntry<(int, int), int>>>{};
  for (final e in months) {
    years.putIfAbsent(e.key.$1, () => []).add(e);
  }
  final sortedYears = years.keys.toList()..sort((a, b) => b.compareTo(a));
  return {
    for (final y in sortedYears)
      y: years[y]!..sort((a, b) => b.key.$2.compareTo(a.key.$2)),
  };
}

/// Memories matching: exact same month+day in earlier years first.
/// Only when there are no exact matches do nearby days (within
/// [nearbyDays]) from earlier years count, labelled "around this day".
({List<T> exact, List<T> nearby}) matchMemories<T>(
  Iterable<T> items,
  DateTime Function(T) dateOf, {
  required DateTime today,
  int nearbyDays = 3,
}) {
  final exact = <T>[];
  final nearby = <T>[];
  for (final item in items) {
    final d = dateOf(item);
    if (d.year >= today.year) continue;
    if (d.month == today.month && d.day == today.day) {
      exact.add(item);
    } else {
      // Calendar distance, wrapping the year boundary (Dec 31 <-> Jan 2)
      // and ignoring leap drift of one day.
      final t = DateTime(today.year, today.month, today.day);
      var best = 1 << 30;
      for (final y in [today.year - 1, today.year, today.year + 1]) {
        final diff = DateTime(y, d.month, d.day).difference(t).inDays.abs();
        if (diff < best) best = diff;
      }
      if (best <= nearbyDays) nearby.add(item);
    }
  }
  int byDateDesc(T a, T b) => dateOf(b).compareTo(dateOf(a));
  exact.sort(byDateDesc);
  nearby.sort(byDateDesc);
  return (exact: exact, nearby: exact.isEmpty ? nearby : const []);
}

/// "1 year ago", "3 years ago" for a memory from [year].
String yearsAgoLabel(int year, int currentYear) {
  final n = currentYear - year;
  if (n <= 0) return 'This year';
  return n == 1 ? '1 year ago' : '$n years ago';
}

/// App-lock relock decision. [timeoutMinutes] 0 = immediately.
/// Returning from a system picker/camera/share sheet gets a short
/// grace so the user is not locked out mid-flow; that grace is the
/// only exception to "immediately" and is documented in Settings.
bool shouldRelock({
  required bool enabled,
  required Duration awayFor,
  required int timeoutMinutes,
  bool externalFlow = false,
}) {
  if (!enabled) return false;
  const grace = Duration(seconds: 15);
  if (externalFlow && awayFor <= grace) return false;
  if (timeoutMinutes <= 0) return true;
  return awayFor >= Duration(minutes: timeoutMinutes);
}

/// Notification gate: a notification may be shown only when the user
/// toggle is on; permission is requested only when the user turns the
/// toggle on or schedules a job, never at first launch.
bool notificationAllowed({required bool toggleOn, required bool permissionGranted}) =>
    toggleOn && permissionGranted;
