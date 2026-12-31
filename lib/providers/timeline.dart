import 'dart:collection';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

typedef RangeReader = Future<List<AssetEntity>> Function(int start, int end);
const pageLength = 48;

class Timeline {
  final _layouts = <int, List<({DateTime? day, int start, int count})>>{};
  List<({DateTime? day, int start, int count})> rows(int width) =>
      _layouts.putIfAbsent(width, () {
        final result = <({DateTime? day, int start, int count})>[];
        int start = 0;
        void group(int n) {
          for (int j = 0; j < n; j += width) {
            result.add((day: null, start: start + j, count: min(width, n - j)));
          }
          start += n;
        }

        for (final e in days.entries) {
          result.add((day: e.key, start: start, count: 0));
          group(e.value);
        }
        if (start < count) group(count - start);
        return result;
      });
  Timeline({
    required this.count,
    required this.read,
    this.days = const {},
    this.videos = 0,
    this.hashes = const [],
    this.memoryIds = const [],
  });
  final int count, videos;
  final Map<DateTime, int> days;
  final List<int> hashes;
  final List<String> memoryIds;
  final RangeReader read;
  final _pages = LinkedHashMap<int, Future<List<AssetEntity>>>();
  AssetEntity? cached(int i) => _loaded[i ~/ pageLength]?[i % pageLength];
  int get residentPages => _pages.length;
  final Map<int, List<AssetEntity>> _loaded = {};
  Iterable<AssetEntity> get resident => _loaded.values.expand((p) => p);
  Future<List<AssetEntity>> page(int index) {
    final key = index ~/ pageLength;
    final hit = _pages.remove(key);
    if (hit != null) return _pages[key] = hit;
    if (_pages.length >= 6) {
      final oldest = _pages.keys.first;
      _loaded.remove(oldest);
      _pages.remove(oldest);
    }
    final start = key * pageLength;
    late Future<List<AssetEntity>> request;
    request = Future.microtask(() async {
      if (_pages[key] != request) return <AssetEntity>[];
      try {
        final end = min(start + pageLength, count);
        final items = await read(start, end);
        if (items.length != end - start) throw StateError('Library changed');
        if (_pages[key] == request) _loaded[key] = items;
        return items;
      } catch (_) {
        if (_pages[key] == request) _pages.remove(key);
        rethrow;
      }
    });
    return _pages[key] = request;
  }

  void reuse(Timeline old) {
    for (final key in old._pages.keys) {
      if (key < hashes.length &&
          key < old.hashes.length &&
          hashes[key] == old.hashes[key] &&
          old._loaded.containsKey(key)) {
        _pages[key] = old._pages[key]!;
        _loaded[key] = old._loaded[key]!;
      }
    }
  }

  late final months = days.keys.map((d) => (d.year, d.month)).toSet().toList()
    ..sort(
      (a, b) => b.$1 != a.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2),
    );
  static Future<List<AssetEntity>> byIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final numeric = ids.map(int.parse).join(',');
    final list = await PhotoManager.getAssetListRange(
      start: 0,
      end: ids.length,
      filterOption: CustomFilter.sql(where: '_id IN ($numeric)'),
    );
    final map = {for (final item in list) item.id: item};
    return [
      for (final id in ids)
        if (map[id] != null) map[id]!,
    ];
  }

  static Future<Timeline> query({
    bool prime = false,
    void Function(List<AssetEntity>)? onFirstRange,
    required String sort,
    required String chip,
    int? year,
    int? month,
    int? day,
    int? minBytes,
    List<String>? only,
    List<String>? folders,
  }) async {
    final from = year == null ? null : DateTime(year, month ?? 1, day ?? 1);
    final until = year == null
        ? null
        : day != null
        ? DateTime(year, month!, day + 1)
        : month != null
        ? DateTime(year, month + 1)
        : DateTime(year + 1);
    final type = chip == 'photos'
        ? RequestType.image
        : chip == 'videos'
        ? RequestType.video
        : RequestType.common;
    final filter = FilterOptionGroup(
      orders: [OrderOption(asc: sort == 'dateOld')],
      createTimeCond: from == null
          ? null
          : DateTimeCond(
              min: from,
              max: until!.subtract(const Duration(milliseconds: 1)),
            ),
    );
    // Overlap the first bounded read with the day-index query. Never prefetch
    // when refreshing an existing snapshot or sorting by a custom ID list.
    Future<List<AssetEntity>>? first;
    if (prime && chip == 'all' && sort == 'dateNew' && minBytes == null && folders == null) {
      first = PhotoManager.getAssetListRange(
        start: 0,
        end: pageLength,
        type: type,
        filterOption: filter,
      ).catchError((Object _) => <AssetEntity>[]);
      if (onFirstRange != null) first.then(onFirstRange);
    }
    final data = await const MethodChannel('moss.storage')
        .invokeMapMethod<String, dynamic>('timeline', {
          'pageSize': pageLength,
          'chip': chip,
          'sort': sort,
          'only': only,
          'folders': folders,
          'minBytes': minBytes,
          'from': from == null ? null : from.millisecondsSinceEpoch ~/ 1000,
          'until': until == null ? null : until.millisecondsSinceEpoch ~/ 1000,
        });
    if (data == null) throw StateError('Missing timeline');
    final ids = (data['ordered'] as List?)?.cast<String>();
    final days = <DateTime, int>{};
    for (final e in (data['days'] as Map).entries) {
      final n = int.parse(e.key as String);
      days[DateTime(n ~/ 10000, n ~/ 100 % 100, n % 100)] = e.value as int;
    }
    return Timeline(
      count: data['count'] as int,
      days: days,
      videos: data['videos'] as int,
      hashes: (data['hashes'] as List).cast<int>(),
      memoryIds: (data['memories'] as List).cast<String>(),
      read: (start, end) async {
        if (ids != null) return byIds(ids.sublist(start, end));
        if (start == 0 && first != null) {
          final pending = first!;
          first = null;
          final range = await pending;
          if (range.length == end) return range;
        }
        return PhotoManager.getAssetListRange(
          start: start,
          end: end,
          type: type,
          filterOption: filter,
        );
      },
    );
  }
}
