import 'timeline.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../services/vault.dart';

import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/diagnostics.dart';
import '../services/jobs.dart';
import '../services/notifications.dart';

enum SortMode { dateNew, dateOld, sizeLarge, name, folder }

extension SortModeLabel on SortMode {
  String get label => switch (this) {
    SortMode.dateNew => 'Newest first',
    SortMode.dateOld => 'Oldest first',
    SortMode.sizeLarge => 'Largest first',
    SortMode.name => 'Name (A–Z)',
    SortMode.folder => 'Folder (A–Z)',
  };
}

enum MossFilter { all, photos, videos, screenshots, favourites, duplicates }

/// Which folders the Photos home grid shows (user addition, Phase 4).
enum HomeFolderMode { camera, selected, all }

extension HomeFolderModeLabel on HomeFolderMode {
  String get label => switch (this) {
    HomeFolderMode.camera => 'Camera folder only',
    HomeFolderMode.selected => 'Selected folders',
    HomeFolderMode.all => 'All folders',
  };
}

/// Grid layout choice, persisted per view (Photos vs folder/album views).
enum MossView { grid, compact, list }

extension MossViewLabel on MossView {
  String get label => switch (this) {
    MossView.grid => 'Grid',
    MossView.compact => 'Compact grid',
    MossView.list => 'List',
  };
}

extension MossFilterLabel on MossFilter {
  String get label => switch (this) {
    MossFilter.all => 'All',
    MossFilter.photos => 'Photos',
    MossFilter.videos => 'Videos',
    MossFilter.screenshots => 'Screenshots',
    MossFilter.favourites => 'Favourites',
    MossFilter.duplicates => 'Duplicates',
  };
}

/// One item in Moss Trash: the original file bytes are kept in the app's
/// private trash folder until restore or 30-day expiry.
class TrashItem {
  TrashItem({
    required this.id,
    required this.title,
    required this.isVideo,
    required this.deletedAt,
    required this.filePath,
    required this.width,
    required this.height,
    required this.size,
    required this.dateTakenMs,
  });

  factory TrashItem.fromJson(Map<String, dynamic> j) => TrashItem(
    id: j['id'] as String,
    title: j['title'] as String? ?? 'Photo',
    isVideo: j['isVideo'] as bool? ?? false,
    deletedAt: DateTime.fromMillisecondsSinceEpoch(j['deletedAt'] as int),
    filePath: j['filePath'] as String,
    width: j['width'] as int? ?? 0,
    height: j['height'] as int? ?? 0,
    size: j['size'] as int? ?? 0,
    dateTakenMs: j['dateTakenMs'] as int? ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isVideo': isVideo,
    'deletedAt': deletedAt.millisecondsSinceEpoch,
    'filePath': filePath,
    'width': width,
    'height': height,
    'size': size,
    'dateTakenMs': dateTakenMs,
  };

  final String id;
  final String title;
  final bool isVideo;
  final DateTime deletedAt;
  final String filePath;
  final int width;
  final int height;
  final int size;
  final int dateTakenMs;

  int get daysLeft => 30 - DateTime.now().difference(deletedAt).inDays;
}

/// One item in the PIN-locked folder: file bytes live in the app's private
/// locked folder, invisible to the system gallery.
class LockedItem {
  LockedItem({
    required this.id,
    required this.title,
    required this.isVideo,
    required this.lockedAt,
    this.album = '',
    required this.filePath,
    required this.width,
    required this.height,
    required this.size,
    required this.dateTakenMs,
  });

  factory LockedItem.fromJson(Map<String, dynamic> j) => LockedItem(
    id: j['id'] as String,
    title: j['title'] as String? ?? 'Photo',
    isVideo: j['isVideo'] as bool? ?? false,
    album: j['album'] as String? ?? '',
    lockedAt: DateTime.fromMillisecondsSinceEpoch(j['lockedAt'] as int),
    filePath: j['filePath'] as String,
    width: j['width'] as int? ?? 0,
    height: j['height'] as int? ?? 0,
    size: j['size'] as int? ?? 0,
    dateTakenMs: j['dateTakenMs'] as int? ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isVideo': isVideo,
    'album': album,
    'lockedAt': lockedAt.millisecondsSinceEpoch,
    'filePath': filePath,
    'width': width,
    'height': height,
    'size': size,
    'dateTakenMs': dateTakenMs,
  };

  final String id;
  final String title;
  final bool isVideo;
  final String album;
  final DateTime lockedAt;
  final String filePath;
  final int width;
  final int height;
  final int size;
  final int dateTakenMs;
}

class GallerySettings {
  MossView photos = MossView.grid, folders = MossView.grid;
  int columns = 4;
}

class GallerySelection {
  final ids = <String>{};
  final pinned = <String, AssetEntity>{};
}

/// Derived Albums data, cached in [GalleryProvider.albumsSummary].
class AlbumsSummary {
  const AlbumsSummary({
    required this.videos,
    required this.screenshots,
    required this.covers,
    required this.folders,
    required this.months,
  });
  final int videos;
  final int screenshots;
  final Map<String, AssetEntity> covers;
  final List<MapEntry<String, int>> folders;
  final List<MapEntry<(int, int), int>> months;
}

class GalleryProvider extends ChangeNotifier {
  bool ready = false, appLock = false;
  Future<void> setAppLock(bool v) async {
    await (await SharedPreferences.getInstance()).setBool("appLock", v);
    appLock = v;
    notifyListeners();
  }

  bool deviceUnlock = false;
  Future<void> setDeviceUnlock(bool v) async {
    await (await SharedPreferences.getInstance()).setBool("deviceUnlock", v);
    deviceUnlock = v;
    notifyListeners();
  }

  /// Local notifications toggle (Settings). Permission is requested
  /// only when this is turned on or a background job is scheduled.
  bool notificationsEnabled = true;
  Future<void> setNotificationsEnabled(bool v) async {
    notificationsEnabled = v;
    MossNotifications().enabled = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('moss_notifications', v);
    if (v) await MossNotifications().requestPermission();
  }

  /// App lock with the Android device credential / biometric
  /// (separate from the locked-folder PIN). Timeout 0 = immediately,
  /// with a short grace when returning from a system picker/camera.
  bool androidAppLock = false;
  int appLockTimeoutMinutes = 0;
  Future<void> setAndroidAppLock(bool v) async {
    androidAppLock = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('moss_android_app_lock', v);
  }

  Future<void> setAppLockTimeout(int minutes) async {
    appLockTimeoutMinutes = minutes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('moss_app_lock_timeout', minutes);
  }

  GalleryProvider();
  final notes = <String, Map<String, List<String>>>{};
  Future<void> annotate(
    List<AssetEntity> items,
    String field,
    String value,
  ) async {
    for (final item in items) {
      final fields = notes.putIfAbsent(item.id, () => {});
      final values = fields.putIfAbsent(field, () => []);
      if (field == 'index') values.clear();
      if (!values.contains(value)) values.add(value);
    }
    await _saveNotes();
    notifyListeners();
  }

  Future<void> _saveNotes() async {
    await (await SharedPreferences.getInstance()).setString(
      'notes',
      jsonEncode(notes),
    );
  }

  void _loadNotes(SharedPreferences prefs) {
    final data = jsonDecode(prefs.getString('notes') ?? '{}') as Map;
    for (final e in data.entries) {
      notes[e.key as String] = {
        for (final f in (e.value as Map).entries)
          f.key as String: List<String>.from(f.value as List),
      };
    }
  }

  // ----- library state -----
  PermissionState _permission = PermissionState.notDetermined;
  PermissionState get permission => _permission;
  bool get hasPermission =>
      _permission == PermissionState.authorized ||
      _permission == PermissionState.limited;

  /// True once the user has denied photo access twice in a row — i.e.
  /// Android will no longer show the system dialog and the user must go
  /// through Settings. The permission prompt offers "Open settings" then.
  bool permissionPermanentlyDenied = false;

  bool loading = false;
  String? error;
  double loadProgress = 0;

  /// True while the remaining pages load in the background after the
  /// first page is already on screen.
  bool loadingMore = false;

  // ----- view options (persisted per view) -----
  final settings = GallerySettings();
  MossView get photosView => settings.photos;
  set photosView(MossView v) => settings.photos = v;
  MossView get folderView => settings.folders;
  set folderView(MossView v) => settings.folders = v;

  List<AssetEntity> assets = [];
  List<AssetPathEntity> albums = [];

  /// asset id -> file size in bytes (filled lazily; see ensureSizes).
  final Map<String, int> sizes = {};

  // ----- user state (all local, survives restarts) -----
  final Set<String> favourites = {};
  List<TrashItem> trash = [];
  List<LockedItem> locked = [];
  String? _pinHash;
  bool get hasPin => _pinHash != null;

  // ----- sort / filter state -----
  SortMode sort = SortMode.dateNew;
  MossFilter chip = MossFilter.all;
  HomeFolderMode homeFolderMode = HomeFolderMode.camera;
  final Set<String> selectedHomeFolders = {};
  List<String> customAlbums = [];
  bool get homeFoldersActive => homeFolderMode != HomeFolderMode.all;
  List<String>? get homeFolderNames => switch (homeFolderMode) {
    HomeFolderMode.camera => const ['Camera'],
    HomeFolderMode.selected => selectedHomeFolders.toList()..sort(),
    HomeFolderMode.all => null,
  };
  String get homeFolderLabel => switch (homeFolderMode) {
    HomeFolderMode.camera => 'Showing Camera folder only',
    HomeFolderMode.selected =>
      'Showing ${selectedHomeFolders.length} selected folder${selectedHomeFolders.length == 1 ? '' : 's'}',
    HomeFolderMode.all => 'Showing all folders',
  };

  /// Default for the home folder filter: camera-only on a fresh install,
  /// all folders for existing users (any saved 2.3.0 preference) so an
  /// update never makes photos appear to vanish.
  static HomeFolderMode resolveHomeFolderMode(SharedPreferences prefs) {
    final saved = prefs.getString('moss_home_folders_mode');
    for (final m in HomeFolderMode.values) {
      if (m.name == saved) return m;
    }
    const existingSignals = [
      'moss_columns',
      'moss_photos_view',
      'moss_folder_view',
      'moss_favourites',
      'notes',
      'moss_pin_hash',
      'appLock',
    ];
    return existingSignals.any(prefs.containsKey)
        ? HomeFolderMode.all
        : HomeFolderMode.camera;
  }

  Future<void> setHomeFolderMode(
    HomeFolderMode mode, {
    Set<String>? selected,
  }) async {
    homeFolderMode = mode;
    if (selected != null) {
      selectedHomeFolders
        ..clear()
        ..addAll(selected);
    }
    clearSelection();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('moss_home_folders_mode', mode.name);
    await prefs.setStringList(
      'moss_home_folders_selected',
      selectedHomeFolders.toList()..sort(),
    );
    _updateQuery();
  }

  Future<bool> createCustomAlbum(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || customAlbums.contains(clean)) return false;
    customAlbums = [...customAlbums, clean];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('moss_custom_albums', customAlbums);
    notifyListeners();
    return true;
  }
  int? filterYear;
  int? filterMonth;
  int? filterDay;
  int? minSizeBytes; // null = any size

  // ----- duplicates scan -----
  bool scanning = false;
  double scanProgress = 0;
  String scanStatus = '';
  List<List<String>> duplicateGroups = [];
  final Set<String> duplicateIds = {};
  final Set<String> similarIds = {};
  final Set<String> blurryIds = {};
  bool scanDone = false;
  bool _scanCancelled = false;
  bool _scanPaused = false;

  /// Resumable batch state for the duplicate scan and the index job.
  /// Persisted after every batch so a crash/close resumes mid-job.
  JobState? duplicateJob;
  JobState? indexJob;
  bool indexing = false;
  double indexProgress = 0;
  String indexStatus = '';
  bool _indexStop = false;
  bool _indexPaused = false;

  Future<void> _saveJob(JobState job) async {
    job.updatedAt = DateTime.now().millisecondsSinceEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('moss_job_${job.type.wireName}', job.encode());
    } catch (_) {
      // Persistence is best-effort; never fail the job over it.
    }
  }

  Future<void> _clearJob(MossJobType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('moss_job_${type.wireName}');
    } catch (_) {}
    if (type == MossJobType.duplicates) duplicateJob = null;
    if (type == MossJobType.photoIndex) indexJob = null;
  }

  // ----- free disk space (via platform channel; null = unavailable) -----
  static const _storageChannel = MethodChannel('moss.storage');
  int? _freeSpaceBytes;
  bool _freeSpaceChecked = false;
  int? get freeSpaceBytes => _freeSpaceBytes;
  bool get freeSpaceChecked => _freeSpaceChecked;

  // ----- multi-select -----
  final selection = GallerySelection();
  Set<String> get selected => selection.ids;

  int get columns => settings.columns;
  set columns(int value) => settings.columns = value;

  // ----- derived -----
  bool get isScreenshotAsset => assets.any((a) => _isScreenshot(a));

  bool _isScreenshot(AssetEntity a) {
    final p = (a.relativePath ?? '').toLowerCase();
    final t = (a.title ?? '').toLowerCase();
    return p.contains('screenshot') || t.contains('screenshot');
  }

  String folderOf(AssetEntity a) {
    final p = a.relativePath;
    if (p == null || p.isEmpty) return 'Unknown';
    final parts = p.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return 'Unknown';
    return parts.last;
  }

  List<AssetEntity> get filteredAssets {
    Iterable<AssetEntity> list = assets;
    switch (chip) {
      case MossFilter.photos:
        list = list.where((a) => a.type == AssetType.image);
      case MossFilter.videos:
        list = list.where((a) => a.type == AssetType.video);
      case MossFilter.screenshots:
        list = list.where(_isScreenshot);
      case MossFilter.favourites:
        list = list.where((a) => favourites.contains(a.id));
      case MossFilter.duplicates:
        list = list.where((a) => duplicateIds.contains(a.id));
      case MossFilter.all:
        break;
    }
    if (filterYear != null) {
      list = list.where((a) => a.createDateTime.year == filterYear);
    }
    if (filterMonth != null) {
      list = list.where((a) => a.createDateTime.month == filterMonth);
    }
    if (filterDay != null) {
      list = list.where((a) => a.createDateTime.day == filterDay);
    }
    if (minSizeBytes != null) {
      list = list.where((a) => (sizes[a.id] ?? 0) >= minSizeBytes!);
    }
    final sorted = list.toList();
    switch (sort) {
      case SortMode.dateNew:
        sorted.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
      case SortMode.dateOld:
        sorted.sort((a, b) => a.createDateTime.compareTo(b.createDateTime));
      case SortMode.sizeLarge:
        sorted.sort((a, b) => (sizes[b.id] ?? 0).compareTo(sizes[a.id] ?? 0));
      case SortMode.name:
        sorted.sort(
          (a, b) => (a.title ?? a.id).toLowerCase().compareTo(
            (b.title ?? b.id).toLowerCase(),
          ),
        );
      case SortMode.folder:
        sorted.sort((a, b) => folderOf(a).compareTo(folderOf(b)));
    }
    return sorted;
  }

  /// On-this-day items. Exact same month+day in earlier years; when
  /// none exist and the catalog is loaded, nearby days (within 3)
  /// from earlier years, labelled "Around this day" in the UI.
  /// Respects the home-folder filter, like the rest of Photos,
  /// because the timeline query already applies it.
  bool get memoriesAreNearby =>
      (timeline?.memoryIds.isEmpty ?? true) &&
      matchMemories(
        assets,
        (a) => a.createDateTime,
        today: DateTime.now(),
      ).exact.isEmpty;

  int get memoryCount {
    final ids = timeline?.memoryIds;
    if (ids != null && ids.isNotEmpty) return ids.length;
    final matched = matchMemories(
      assets,
      (a) => a.createDateTime,
      today: DateTime.now(),
    );
    return matched.exact.length + matched.nearby.length;
  }

  Future<List<AssetEntity>> loadMemories() async {
    final ids = timeline?.memoryIds;
    if (ids == null || ids.isEmpty) {
      final matched = matchMemories(
        assets,
        (a) => a.createDateTime,
        today: DateTime.now(),
      );
      return [...matched.exact, ...matched.nearby];
    }
    final result = <AssetEntity>[];
    for (var i = 0; i < ids.length; i += pageLength) {
      result.addAll(
        await Timeline.byIds(
          ids.sublist(i, math.min(i + pageLength, ids.length)),
        ),
      );
    }
    return result;
  }

  /// Photos taken today (same month + day) in past years.
  List<AssetEntity> get memories {
    final now = DateTime.now();
    return assets
        .where(
          (a) =>
              a.createDateTime.month == now.month &&
              a.createDateTime.day == now.day &&
              a.createDateTime.year < now.year,
        )
        .toList()
      ..sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
  }

  AlbumsSummary? _albumsSummary;

  /// Folder/month counts and covers for Albums, computed once per
  /// catalog change instead of on every build (Phase 1).
  AlbumsSummary get albumsSummary {
    final cached = _albumsSummary;
    if (cached != null) return cached;
    var videos = 0;
    var screenshots = 0;
    final covers = <String, AssetEntity>{};
    final folderCounts = <String, int>{};
    final monthCounts = <(int, int), int>{};
    for (final a in assets) {
      if (a.type == AssetType.video) videos++;
      if (_isScreenshot(a)) screenshots++;
      final f = folderOf(a);
      covers.putIfAbsent(f, () => a);
      folderCounts[f] = (folderCounts[f] ?? 0) + 1;
      final k = (a.createDateTime.year, a.createDateTime.month);
      monthCounts[k] = (monthCounts[k] ?? 0) + 1;
    }
    const priority = ['Camera', 'Screenshots', 'Downloads'];
    final folders = folderCounts.entries.toList()
      ..sort((a, b) {
        final pa = priority.indexOf(a.key);
        final pb = priority.indexOf(b.key);
        if (pa >= 0 || pb >= 0) {
          if (pa < 0) return 1;
          if (pb < 0) return -1;
          return pa.compareTo(pb);
        }
        final recent = covers[b.key]!.createDateTime.compareTo(
          covers[a.key]!.createDateTime,
        );
        return recent != 0 ? recent : b.value.compareTo(a.value);
      });
    final months = monthCounts.entries.toList()
      ..sort(
        (a, b) => b.key.$1 != a.key.$1
            ? b.key.$1.compareTo(a.key.$1)
            : b.key.$2.compareTo(a.key.$2),
      );
    return _albumsSummary = AlbumsSummary(
      videos: videos,
      screenshots: screenshots,
      covers: covers,
      folders: folders,
      months: months,
    );
  }

  /// Months present in the library, newest first, as (year, month).
  List<(int, int)> get availableMonths {
    if (timeline != null && timeline!.months.isNotEmpty)
      return timeline!.months;
    final set = <(int, int)>{};
    for (final a in assets) {
      set.add((a.createDateTime.year, a.createDateTime.month));
    }
    final list = set.toList()
      ..sort(
        (a, b) => b.$1 != a.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2),
      );
    return list;
  }

  int get totalKnownBytes =>
      assets.fold<int>(0, (p, a) => p + (sizes[a.id] ?? 0));

  // ----- storage breakdown (Profile tab) -----
  int get photosBytes => assets
      .where((a) => a.type == AssetType.image)
      .fold<int>(0, (p, a) => p + (sizes[a.id] ?? 0));

  int get videosBytes => assets
      .where((a) => a.type == AssetType.video)
      .fold<int>(0, (p, a) => p + (sizes[a.id] ?? 0));

  int get screenshotsBytes => assets
      .where(_isScreenshot)
      .fold<int>(0, (p, a) => p + (sizes[a.id] ?? 0));

  int get downloadsBytes => assets
      .where((a) => (a.relativePath ?? '').toLowerCase().contains('download'))
      .fold<int>(0, (p, a) => p + (sizes[a.id] ?? 0));

  /// Biggest folders by known size, top 5, as (folder name, bytes).
  List<(String, int)> get biggestFolders {
    final byFolder = <String, int>{};
    for (final a in assets) {
      final f = folderOf(a);
      byFolder[f] = (byFolder[f] ?? 0) + (sizes[a.id] ?? 0);
    }
    final list = byFolder.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(5).map((e) => (e.key, e.value)).toList();
  }

  /// Bytes wasted on extra copies: every duplicate group keeps one copy,
  /// the rest are waste.
  int get duplicateWasteBytes {
    var waste = 0;
    for (final group in duplicateGroups) {
      final sized = group
          .map((id) => sizes[id] ?? 0)
          .where((s) => s > 0)
          .toList();
      if (sized.length > 1) {
        sized.sort();
        waste += sized.sublist(0, sized.length - 1).fold(0, (p, e) => p + e);
      }
    }
    return waste;
  }

  int get trashBytes => trash.fold<int>(0, (p, t) => p + t.size);

  /// Free space on the shared storage volume, via the platform channel.
  /// Returns null when it cannot be obtained — the UI omits it then.
  Future<int?> refreshFreeSpace() async {
    try {
      final bytes = await _storageChannel.invokeMethod<int>('getFreeSpace');
      _freeSpaceBytes = bytes;
      _freeSpaceChecked = true;
      notifyListeners();
      return bytes;
    } catch (_) {
      _freeSpaceChecked = true;
      notifyListeners();
      return null;
    }
  }

  bool sizesComplete = false;
  bool sizesUnavailable = false;
  int get knownSizeCount => assets.where((a) => sizes.containsKey(a.id)).length;
  String get storageSummary {
    if (!hasPermission) return 'Allow media access to see storage.';
    if (sizesUnavailable) return 'Sizes unavailable. Tap to retry.';
    if (!sizesComplete) return 'Reading media sizes…';
    return '${formatBytes(totalKnownBytes)} across $knownSizeCount of ${assets.length} items';
  }

  List<AssetEntity> get biggestFiles {
    final list = assets.toList()
      ..sort((a, b) => (sizes[b.id] ?? 0).compareTo(sizes[a.id] ?? 0));
    return list.take(20).toList();
  }

  // ----- init / loading -----

  Future<void> init() async {
    MossLog().log('app', 'Moss $kMossVersion+$kMossBuild started');
    try {
      await _loadLocalState();
    } catch (e) {
      MossLog().log('init', 'Failed to load local state: $e', level: 'error');
    } finally {
      // Always leave the black gate screen, even if local state
      // failed to load: defaults are safer than a dead app.
      ready = true;
    }
    try {
      _permission = await PhotoManager.requestPermissionExtend();
    } catch (e) {
      MossLog().log(
        'permission',
        'Permission request failed: $e',
        level: 'error',
      );
    }
    MossLog().log('permission', 'Permission result: $_permission');
    notifyListeners();
    if (hasPermission) {
      await loadLibrary();
    }
    await guardStartupStep('import background results', _importBackgroundResults);
  }

  /// Background (WorkManager) runs write results natively; import them
  /// into notes / duplicate groups on next launch, then clear them.
  Future<void> _importBackgroundResults() async {
    final results = await MossJobScheduler.consumeResults();
    if (results == null) return;
    final index = results['index'];
    if (index is Map && index.isNotEmpty) {
      for (final e in index.entries) {
        final fields = notes.putIfAbsent(e.key as String, () => {});
        fields['index'] = [e.value as String];
      }
      await _saveNotes();
      indexStatus = 'Background indexing finished (${index.length} photos).';
      MossLog().log('job', indexStatus);
    }
    final groups = results['duplicates'];
    if (groups is List && groups.isNotEmpty) {
      duplicateGroups = [
        for (final g in groups) List<String>.from(g as List),
      ];
      duplicateIds
        ..clear()
        ..addAll(duplicateGroups.expand((g) => g));
      scanDone = true;
      scanStatus =
          '${duplicateGroups.length} duplicate groups '
          '(background scan)';
      MossLog().log('job', scanStatus);
    }
    notifyListeners();
  }

  Future<void> requestPermission() async {
    final wasDenied = _permission == PermissionState.denied;
    try {
      _permission = await PhotoManager.requestPermissionExtend();
    } catch (e) {
      MossLog().log(
        'permission',
        'Permission request failed: $e',
        level: 'error',
      );
    }
    if (_permission == PermissionState.denied && wasDenied) {
      permissionPermanentlyDenied = true;
    }
    MossLog().log('permission', 'Permission request result: $_permission');
    notifyListeners();
    if (hasPermission) await loadLibrary();
  }

  /// Opens the system Settings page for Moss (used when photo access was
  /// permanently denied and Android won't show the dialog any more).
  Future<void> openSettings() async {
    try {
      await PhotoManager.openSetting();
    } catch (e) {
      MossLog().log('permission', 'Open settings failed: $e', level: 'error');
    }
  }

  int _loadGen = 0;

  /// Loads the library with a 30-second watchdog: if the first page has
  /// not arrived by then, the user gets a visible error with a retry
  /// button (and a notification) instead of staring at a loading screen
  /// forever. A late success still recovers: [_loadLibraryInner] clears
  /// the error when the first page does arrive.
  Future<void>? _loadInFlight;
  bool _loadQueued = false;

  /// Coalesced: overlapping refresh triggers (resume + media change +
  /// tab switch) share one load instead of stacking "Load started"
  /// entries and duplicate timeline queries. A trigger that arrives
  /// mid-load queues exactly one follow-up.
  Future<void> loadLibrary() {
    final inFlight = _loadInFlight;
    if (inFlight != null) {
      _loadQueued = true;
      return inFlight;
    }
    late final Future<void> run;
    run = _loadLibraryOnce().whenComplete(() async {
      if (identical(_loadInFlight, run)) _loadInFlight = null;
      if (_loadQueued && !_closed) {
        _loadQueued = false;
        await loadLibrary();
      }
    });
    _loadInFlight = run;
    return run;
  }

  Future<void> _loadLibraryOnce() async {
    _loadGen++;
    _sizing = null;
    final gen = _loadGen;
    loading = timeline == null;
    error = null;
    loadProgress = 0;
    notifyListeners();
    MossLog().log('library', 'Load started');
    try {
      await _loadLibraryInner(gen).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      if (gen != _loadGen) return;
      error =
          'Loading your photos is taking too long. '
          'Please check photo permission and try again.';
      loading = false;
      MossLog().log('library', 'Load timed out after 30s', level: 'error');
      await MossNotifications().showLibraryLoadFailed(
        'Loading your photos is taking too long. Open Moss to try again.',
      );
      notifyListeners();
    } catch (e) {
      if (gen != _loadGen) return;
      error = e.toString();
      loading = false;
      MossLog().log('library', 'Load failed: $e', level: 'error');
      await MossNotifications().showLibraryLoadFailed(
        'Could not load your photos. Open Moss to try again.',
      );
      notifyListeners();
    }
  }

  Timeline? timeline;
  void Function(List<AssetEntity>)? warmFirstRow;
  Stopwatch? _firstThumbnail;
  bool get timingThumbnail => _firstThumbnail?.isRunning ?? false;
  void thumbnailPainted() {
    if (!timingThumbnail) return;
    _firstThumbnail!.stop();
    MossLog().log(
      'performance',
      'First Photos thumbnail after permission: ${_firstThumbnail!.elapsedMilliseconds} ms',
    );
  }

  bool _listening = false;
  Timer? _changeTimer;
  bool _closed = false;
  bool _catalogWanted = false;
  bool _catalogStale = false;
  bool _mediaChanged = false;
  bool catalogReady = false;
  String? catalogError;
  int _catalogGen = 0;

  Future<void> _loadLibraryInner(int gen) async {
    final previous = timeline;
    _firstThumbnail ??= (Stopwatch()..start());
    final next = await Timeline.query(
      prime: previous == null,
      onFirstRange: (items) {
        if (!_closed && gen == _loadGen && !appLock) warmFirstRow?.call(items);
      },
      sort: sort.name,
      chip: chip.name,
      year: filterYear,
      month: filterMonth,
      day: filterDay,
      minBytes: minSizeBytes,
      folders: homeFolderNames,
      only: switch (chip) {
        MossFilter.favourites => favourites.toList(),
        MossFilter.duplicates => duplicateIds.toList(),
        _ => null,
      },
    );
    if (gen != _loadGen || _closed) return;
    if (previous != null && !_queryChanged) next.reuse(previous);
    final changed =
        previous == null ||
        previous.count != next.count ||
        !listEquals(previous.hashes, next.hashes) ||
        !mapEquals(previous.days, next.days) ||
        !listEquals(previous.memoryIds, next.memoryIds);
    if (changed || _queryChanged) timeline = next;
    _queryChanged = false;
    loading = false;
    loadProgress = 1;
    error = null;
    if (changed) {
      sizes.clear();
      sizesComplete = false;
      sizesUnavailable = false;
      _purgeExpiredTrash();
    }
    final mediaChanged = _mediaChanged;
    _mediaChanged = false;
    if (catalogReady &&
        (mediaChanged || changed) &&
        !_matchesCatalog(next)) {
      // Media changed under a cached catalog: refresh now if a catalog
      // screen is showing, otherwise mark stale and refresh on return.
      if (_catalogWanted) {
        unawaited(loadCatalog());
      } else {
        _catalogStale = true;
      }
    } else if (_catalogWanted && !catalogReady) {
      unawaited(loadCatalog());
    }
    notifyListeners();
    if (!_listening) {
      _listening = true;
      PhotoManager.addChangeCallback(_mediaChange);
      try {
        await PhotoManager.startChangeNotify();
      } catch (_) {
        PhotoManager.removeChangeCallback(_mediaChange);
        _listening = false;
      }
    }
  }

  bool _matchesCatalog(Timeline next) {
    if (hasActiveFilters ||
        homeFoldersActive ||
        chip != MossFilter.all ||
        sort != SortMode.dateNew ||
        assets.length != next.count)
      return false;
    for (var i = 0; i < assets.length; i += pageLength) {
      var hash = 17;
      for (final a in assets.skip(i).take(pageLength)) {
        hash =
            ((hash * 31 + int.parse(a.id)) * 31 + (a.createDateSecond ?? 0)) *
                31 +
            (a.modifiedDateSecond ?? 0);
      }
      if (hash != next.hashes[i ~/ pageLength]) return false;
    }
    return true;
  }

  bool _queryChanged = false;
  void _updateQuery() {
    if (timeline == null && !loading) {
      notifyListeners();
      return;
    }
    _queryChanged = true;
    unawaited(loadLibrary());
  }

  void _mediaChange(MethodCall call) {
    _mediaChanged = true;
    scheduleRefresh();
  }
  void scheduleRefresh() {
    _changeTimer?.cancel();
    _changeTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final p = await PhotoManager.getPermissionState(
          requestOption: const PermissionRequestOption(),
        );
        if (_closed) return;
        _permission = p;
        if (hasPermission) {
          await loadLibrary();
        } else {
          _loadGen++;
          _catalogGen++;
          timeline = null;
          assets = [];
          catalogReady = false;
          _catalogStale = false;
          _albumsSummary = null;
          _pinned.clear();
          selected.clear();
          loadingMore = false;
          notifyListeners();
        }
      } catch (_) {
        if (!_closed && hasPermission) await loadLibrary();
      }
    });
  }

  /// Albums/Search ask for the catalog; Photos releases it. The loaded
  /// catalog stays cached across tab switches (Phase 1) and is only
  /// reloaded when media changed while it was cached ([_catalogStale])
  /// or on an explicit [loadCatalog] retry.
  void needCatalog(bool value) {
    _catalogWanted = value;
    if (!value) return;
    if (timeline != null &&
        (!catalogReady || _catalogStale) &&
        !loadingMore)
      unawaited(loadCatalog());
  }

  Future<void> loadCatalog() async {
    final gen = ++_catalogGen;
    loadingMore = true;
    catalogError = null;
    notifyListeners();
    try {
      final token = RootIsolateToken.instance!;
      final records = await compute(_catalog, token);
      if (gen != _catalogGen) return;
      assets = records;
      catalogReady = true;
      _catalogStale = false;
      _albumsSummary = null;
    } catch (e) {
      if (gen == _catalogGen) catalogError = 'Could not read the library.';
    } finally {
      if (gen == _catalogGen) {
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    _loadGen++;
    _catalogGen++;
    _changeTimer?.cancel();
    if (_listening) {
      PhotoManager.removeChangeCallback(_mediaChange);
      unawaited(PhotoManager.stopChangeNotify());
    }
    super.dispose();
  }

  Future<void> refresh() => loadLibrary();

  // ----- local persistence -----

  Future<Directory> get _docs async => getApplicationDocumentsDirectory();

  Future<void> _loadLocalState() async {
    final prefs = await SharedPreferences.getInstance();
    favourites
      ..clear()
      ..addAll(prefs.getStringList('moss_favourites') ?? []);
    columns = prefs.getInt("moss_columns") ?? 4;
    photosView = MossView.values.firstWhere(
      (v) => v.name == prefs.getString('moss_photos_view'),
      orElse: () => MossView.grid,
    );
    folderView = MossView.values.firstWhere(
      (v) => v.name == prefs.getString('moss_folder_view'),
      orElse: () => MossView.grid,
    );
    try {
      _loadNotes(prefs);
    } on FormatException {
      notes.clear();
    }
    homeFolderMode = resolveHomeFolderMode(prefs);
    selectedHomeFolders
      ..clear()
      ..addAll(prefs.getStringList('moss_home_folders_selected') ?? []);
    customAlbums = prefs.getStringList('moss_custom_albums') ?? [];
    if (!prefs.containsKey('moss_home_folders_mode')) {
      await prefs.setString('moss_home_folders_mode', homeFolderMode.name);
    }
    deviceUnlock = prefs.getBool("deviceUnlock") ?? false;
    notificationsEnabled = prefs.getBool('moss_notifications') ?? true;
    MossNotifications().enabled = notificationsEnabled;
    androidAppLock = prefs.getBool('moss_android_app_lock') ?? false;
    appLockTimeoutMinutes = prefs.getInt('moss_app_lock_timeout') ?? 0;
    duplicateJob = JobState.decode(
      MossJobType.duplicates,
      prefs.getString('moss_job_duplicates'),
    );
    indexJob = JobState.decode(
      MossJobType.photoIndex,
      prefs.getString('moss_job_index'),
    );
    if (duplicateJob?.resumable ?? false) {
      scanStatus =
          'Duplicate scan paused at ${duplicateJob!.cursor} of '
          '${duplicateJob!.total}. Resume to continue.';
    }
    if (indexJob?.resumable ?? false) {
      indexStatus =
          'Indexing paused at ${indexJob!.cursor} of ${indexJob!.total}. '
          'Resume to continue.';
    }
    _pinHash = prefs.getString('moss_pin_hash');
    appLock = hasPin && (prefs.getBool("appLock") ?? false);
    ready = true;
    final dir = await _docs;
    final trashFile = File('${dir.path}/moss_trash.json');
    if (await trashFile.exists()) {
      try {
        final raw = jsonDecode(await trashFile.readAsString()) as List;
        trash = raw
            .map((e) => TrashItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        Vault.blocked.add("trash");
        trash = [];
      }
    }
    final lockedFile = File('${dir.path}/moss_locked.json');
    if (await lockedFile.exists()) {
      try {
        final raw = await Vault.readLocked(lockedFile);
        locked = raw
            .map((e) => LockedItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        Vault.blocked.add("locked");
        locked = [];
      }
    }
  }

  Future<void> _saveFavourites() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('moss_favourites', favourites.toList());
  }

  Future<void> _saveTrash() =>
      Vault.writeIndex('trash', trash.map((t) => t.toJson()).toList());
  Future<void> _saveLocked() =>
      Vault.writeIndex('locked', locked.map((t) => t.toJson()).toList());

  Future<Directory> _trashDir() async {
    final dir = Directory('${(await _docs).path}/moss_trash');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _lockedDir() async {
    final dir = Directory('${(await _docs).path}/moss_locked');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  void _purgeExpiredTrash() {
    final now = DateTime.now();
    final expired = trash.where(
      (t) => now.difference(t.deletedAt).inDays >= 30,
    );
    for (final t in expired) {
      File(t.filePath).delete().catchError((_) => File(t.filePath));
    }
    if (expired.isNotEmpty) {
      trash.removeWhere((t) => now.difference(t.deletedAt).inDays >= 30);
      _saveTrash();
    }
  }

  // ----- favourites -----

  Future<void> toggleFavourite(String id) async {
    if (favourites.contains(id)) {
      favourites.remove(id);
    } else {
      favourites.add(id);
    }
    await _saveFavourites();
    if (chip == MossFilter.favourites)
      _updateQuery();
    else
      notifyListeners();
  }

  bool isFavourite(String id) => favourites.contains(id);

  // ----- Quick Share (system share sheet, original file, offline) -----

  /// Shares the ORIGINAL files of [items] through the Android share sheet.
  /// Fully offline — no upload, the file goes straight to the app the user
  /// picks (WhatsApp, Gmail, …).
  Future<bool> shareAssets(List<AssetEntity> items) async {
    if (items.isEmpty) return false;
    final files = <XFile>[];
    for (final a in items) {
      final f = await a.loadFile();
      if (f != null && await f.exists()) {
        files.add(XFile(f.path, name: a.title ?? 'photo'));
      }
    }
    if (files.isEmpty) return false;
    await SharePlus.instance.share(ShareParams(files: files));
    return true;
  }

  /// One-tap share of a single photo — the Quick Share button.
  Future<bool> quickShare(AssetEntity asset) => shareAssets([asset]);

  /// Shares a file that lives in Moss's private folders (trash / locked).
  Future<bool> shareLocalFile(String path, {String name = 'photo'}) async {
    final f = File(path);
    if (!await f.exists()) return false;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path, name: name)]),
    );
    return true;
  }

  // ----- copy / move between folders -----

  /// All folder names present in the library, most items first.
  Map<String, String> _destinations = {};
  Future<void> loadDestinations() async {
    if (timeline == null || catalogReady) return;
    _destinations =
        await _storageChannel.invokeMapMethod<String, String>('folders') ?? {};
  }

  List<String> get folderNames {
    if (!catalogReady && _destinations.isNotEmpty)
      return _destinations.keys.toList();
    final counts = <String, int>{};
    for (final a in assets) {
      final f = folderOf(a);
      counts[f] = (counts[f] ?? 0) + 1;
    }
    final list = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.map((e) => e.key).toList();
  }

  /// The MediaStore relative path (e.g. "DCIM/Camera/") of a folder,
  /// taken from an asset that lives in it. Null when no asset is in it.
  String? relativePathOfFolder(String folder) {
    if (!catalogReady && _destinations.containsKey(folder))
      return _destinations[folder];
    for (final a in assets) {
      if (folderOf(a) == folder) {
        final p = a.relativePath;
        if (p != null && p.isNotEmpty) return p;
      }
    }
    return null;
  }

  /// Copy [items] into a folder. [destFolder] is an existing folder name
  /// (copies land next to that folder's other files) or, when
  /// [isNewFolder] is true, a brand-new folder created under Pictures/.
  /// Returns the assets that were copied successfully.
  // Verify the saved media before allowing a move or removing a private copy.
  static Future<bool> _verified(File source, AssetEntity saved) async {
    final result = await saved.loadFile();
    if (result == null ||
        result.path == source.path ||
        await result.length() != await source.length())
      return false;
    return Isolate.run(
      () async =>
          await sha256.bind(source.openRead()).first ==
          await sha256.bind(result.openRead()).first,
    );
  }

  void _added(AssetEntity saved) {
    if (catalogReady) {
      assets.removeWhere((a) => a.id == saved.id);
      _albumsSummary = null;
      assets.insert(0, saved);
    }
    notifyListeners();
    scheduleRefresh();
  }

  Future<void> _removed(Set<String> ids) async {
    if (ids.isEmpty) return;
    assets.removeWhere((a) => ids.contains(a.id));
    _albumsSummary = null;
    favourites.removeAll(ids);
    selected.removeAll(ids);
    for (final id in ids) {
      _pinned.remove(id);
      sizes.remove(id);
    }
    notifyListeners();
    scheduleRefresh();
    await _saveFavourites();
  }

  Future<List<AssetEntity>> copyAssets(
    List<AssetEntity> items, {
    required String destFolder,
    bool isNewFolder = false,
  }) async {
    final destRel = isNewFolder
        ? 'Pictures/$destFolder/'
        : (relativePathOfFolder(destFolder) ?? 'Pictures/$destFolder/');
    final copied = <AssetEntity>[];
    for (final a in items) {
      File? file;
      try {
        file = await a.loadFile();
      } catch (_) {
        continue;
      }
      if (file == null) continue;
      try {
        late AssetEntity saved;
        if (a.type == AssetType.video) {
          saved = await PhotoManager.editor.saveVideo(
            file,
            title: a.title,
            relativePath: destRel,
            creationDate: a.createDateTime,
          );
        } else {
          saved = await PhotoManager.editor.saveImageWithPath(
            file.path,
            title: a.title,
            relativePath: destRel,
            creationDate: a.createDateTime,
          );
        }
        if (saved.id != a.id && await _verified(file, saved)) {
          _added(saved);
          copied.add(a);
        }
      } catch (_) {
        // One failed file must not stop the rest.
      }
    }

    return copied;
  }

  /// Move [items] into a folder: copy, then delete the originals.
  /// Returns the assets that were moved successfully.
  Future<List<AssetEntity>> moveAssets(
    List<AssetEntity> items, {
    required String destFolder,
    bool isNewFolder = false,
  }) async {
    final copied = await copyAssets(
      items,
      destFolder: destFolder,
      isNewFolder: isNewFolder,
    );
    if (copied.isEmpty) return copied;
    final deleted = await _deleteBatch(copied);
    await _removed(deleted);
    return copied.where((a) => deleted.contains(a.id)).toList();
  }

  // ----- sizes / storage -----

  // A snapshot includes later pages too. Concurrent consumers share one call.
  Future<void>? _sizing;
  Future<void> ensureSizes() {
    if (!hasPermission || sizesComplete) return Future.value();
    return _sizing ??= _readSizes(_loadGen);
  }

  Future<void> _readSizes(int generation) async {
    sizesUnavailable = false;
    try {
      final result = await _storageChannel.invokeMapMethod<String, int>(
        'getMediaSizes',
      );
      if (generation != _loadGen) return;
      if (result == null) throw StateError('Missing size snapshot');
      sizes.addAll(result);
      sizesComplete = true;
    } catch (_) {
      if (generation != _loadGen) return;
      sizesUnavailable = true;
    } finally {
      if (generation == _loadGen) {
        _sizing = null;
        notifyListeners();
      }
    }
  }

  // ----- duplicates / similar / blurry scan -----

  /// Exact duplicates by SHA-256 of the file bytes (photos only — hashing
  /// whole videos would take too long and drain battery).
  /// Similar = same dimensions with a file size within 15%.
  /// Possible blurry = very few bytes per pixel for its resolution.
  /// All three are labelled honestly in the UI; nothing is auto-deleted.
  ///
  /// Only matching byte lengths need a file read. Stop between streams.
  /// Batch duplicate scan. Processes at most [batchSize] same-size
  /// candidates per run (0 = all remaining, never the default),
  /// persists hashes + cursor after every batch, and resumes from
  /// [duplicateJob] after pause, close or crash instead of restarting.
  Future<void> scanDuplicates({int batchSize = 250}) async {
    if (scanning) return;
    scanning = true;
    _scanCancelled = false;
    _scanPaused = false;
    scanDone = false;
    scanStatus = 'Starting scan\u2026';
    notifyListeners();
    MossLog().log('scan', 'Duplicate scan started (batch $batchSize)');
    try {
      final generation = _loadGen;
      await ensureSizes();
      if (generation != _loadGen || !sizesComplete) {
        throw StateError('Media sizes unavailable. Please retry.');
      }
      final entries = <_ScanEntry>[];
      blurryIds.clear();
      for (final a in assets) {
        if (a.type != AssetType.image) continue;
        final size = sizes[a.id];
        if (size == null || size <= 0) continue;
        final pixels = math.max(1, a.width * a.height);
        if (size / pixels < 0.05) blurryIds.add(a.id);
        entries.add(
          _ScanEntry(
            id: a.id,
            asset: a,
            size: size,
            dims: '${a.width}x${a.height}',
          ),
        );
      }
      final byDims = <String, List<(String, int)>>{};
      for (final e in entries) {
        byDims.putIfAbsent(e.dims, () => []).add((e.id, e.size));
      }
      final counts = <int, int>{};
      for (final e in entries) {
        counts[e.size] = (counts[e.size] ?? 0) + 1;
      }
      // Deterministic candidate order so a persisted cursor is valid
      // across restarts even if the catalog order changes.
      final candidates = entries.where((e) => counts[e.size]! > 1).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      var job = duplicateJob;
      if (job == null || job.done || job.total != candidates.length) {
        job = JobState(type: MossJobType.duplicates);
        duplicateJob = job;
      }
      job
        ..batchSize = batchSize
        ..total = candidates.length
        ..paused = false;
      final limit = batchSize <= 0
          ? candidates.length
          : math.min(candidates.length, job.cursor + batchSize);
      for (var i = job.cursor; i < limit; i++) {
        if (_scanCancelled || _scanPaused) break;
        final e = candidates[i];
        if (!job.hashes.containsKey(e.id)) {
          try {
            final file = await e.asset.loadFile();
            if (file != null) {
              final hash = await sha256.bind(file.openRead()).first;
              job.hashes[e.id] = hash.toString();
            }
          } on PlatformException {
            // Unreadable file: skip it, keep the batch going.
          } on FileSystemException {
            // Same: one bad file must not kill the whole scan.
          }
        }
        job.cursor = i + 1;
        if (i % 20 == 0 || i == limit - 1) {
          scanProgress = candidates.isEmpty
              ? 1
              : .1 + .9 * job.cursor / candidates.length;
          scanStatus =
              'Checking matching sizes \u00b7 ${job.cursor} of '
              '${candidates.length}';
          await _saveJob(job);
          notifyListeners();
        }
      }
      final byHash = <String, List<String>>{};
      job.hashes.forEach(
        (id, hash) => byHash.putIfAbsent(hash, () => []).add(id),
      );
      _finalizeScan(byHash, byDims);
      job.done = job.cursor >= candidates.length && !_scanCancelled;
      job.paused = _scanPaused && !job.done;
      await _saveJob(job);
      if (_scanCancelled) {
        scanStatus =
            'Stopped \u2014 partial results '
            '(${duplicateGroups.length} duplicate groups so far)';
        await _clearJob(MossJobType.duplicates);
      } else if (_scanPaused) {
        scanStatus =
            'Paused at ${job.cursor} of ${candidates.length} \u00b7 '
            '${duplicateGroups.length} duplicate groups so far. '
            'Resume to continue.';
      } else if (!job.done) {
        scanStatus =
            'Batch done: ${job.cursor} of ${candidates.length} checked '
            '\u00b7 ${duplicateGroups.length} duplicate groups so far. '
            'Run the next batch to continue.';
      } else {
        scanStatus =
            '${duplicateGroups.length} duplicate groups, '
            '${similarIds.length} similar, ${blurryIds.length} '
            'possibly blurry';
        await _clearJob(MossJobType.duplicates);
      }
    } catch (e) {
      scanStatus = 'Scan failed: $e';
      MossLog().log('scan', 'Scan failed: $e', level: 'error');
      unawaited(
        MossNotifications().showJobFailed(
          'Duplicate scan failed',
          'Open Moss to retry. Progress so far is saved.',
        ),
      );
    } finally {
      scanning = false;
      scanDone = true;
      final job = duplicateJob;
      scanProgress = job == null || job.done ? 1 : job.progress;
      if (!scanStatus.startsWith('Scan failed:') &&
          !_scanCancelled &&
          !_scanPaused &&
          (job == null || job.done)) {
        MossLog().log('scan', 'Scan finished: $scanStatus');
        unawaited(
          MossNotifications().showScanComplete(
            groups: duplicateGroups.length,
            similar: similarIds.length,
            blurry: blurryIds.length,
          ),
        );
      }
      notifyListeners();
    }
  }

  /// Pause after the current file; progress is persisted for resume.
  void pauseScan() => _scanPaused = true;

  /// Cancel a running scan and drop its saved progress.
  /// Results found so far are kept.
  void stopScan() {
    _scanCancelled = true;
  }

  // ----- index job (batch, resumable) -----

  /// Indexes text/objects for images in batches of [batchSize]
  /// (0 = all remaining). With [onlyIds] null it covers every
  /// unindexed image in the cached catalog. Progress persists after
  /// every photo; pause/resume/cancel are supported and a crash or
  /// close resumes from the saved cursor.
  Future<void> indexPhotos({
    int batchSize = 250,
    List<String>? onlyIds,
  }) async {
    if (indexing) return;
    indexing = true;
    _indexStop = false;
    _indexPaused = false;
    notifyListeners();
    try {
      var job = indexJob;
      final queue = onlyIds ??
          assets
              .where(
                (a) =>
                    a.type == AssetType.image &&
                    (notes[a.id]?['index'] ?? const []).isEmpty,
              )
              .map((a) => a.id)
              .toList();
      if (job == null ||
          job.done ||
          (onlyIds != null && job.queueIds.join(',') != onlyIds.join(','))) {
        job = JobState(
          type: MossJobType.photoIndex,
          queueIds: onlyIds ?? queue,
        );
        indexJob = job;
      }
      final ids = job.queueIds.isNotEmpty ? job.queueIds : queue;
      job
        ..batchSize = batchSize
        ..total = ids.length
        ..paused = false;
      final byIdMap = {for (final a in assets) a.id: a};
      final limit = batchSize <= 0
          ? ids.length
          : math.min(ids.length, job.cursor + batchSize);
      for (var i = job.cursor; i < limit; i++) {
        if (_indexStop || _indexPaused) break;
        final id = ids[i];
        final asset = byIdMap[id];
        if (asset != null && !job.processedIds.contains(id)) {
          try {
            final file = await asset.loadFile();
            if (file != null) {
              final text = await Vault.channel.invokeMethod<String>(
                'index',
                {'path': file.path},
              );
              await annotate([asset], 'index', text ?? '');
            }
          } catch (_) {
            // One unreadable photo must not kill the batch.
          }
          job.processedIds.add(id);
        }
        job.cursor = i + 1;
        indexProgress = ids.isEmpty ? 1 : job.cursor / ids.length;
        indexStatus = 'Indexing ${job.cursor} of ${ids.length}';
        await _saveJob(job);
        notifyListeners();
      }
      job.done = job.cursor >= ids.length && !_indexStop;
      job.paused = _indexPaused && !job.done;
      await _saveJob(job);
      if (_indexStop) {
        indexStatus =
            'Indexing stopped at ${job.cursor} of ${ids.length}. '
            'Indexed photos stay searchable.';
        await _clearJob(MossJobType.photoIndex);
      } else if (_indexPaused) {
        indexStatus =
            'Indexing paused at ${job.cursor} of ${ids.length}. '
            'Resume to continue.';
      } else if (!job.done) {
        indexStatus =
            'Batch done: ${job.cursor} of ${ids.length} indexed. '
            'Run the next batch to continue.';
      } else {
        indexStatus = 'Indexing finished (${ids.length} photos).';
        await _clearJob(MossJobType.photoIndex);
        unawaited(
          MossNotifications().showJobComplete(
            'Indexing finished',
            '${ids.length} photos are now searchable by text and objects.',
          ),
        );
      }
      MossLog().log('job', indexStatus);
    } catch (e) {
      indexStatus = 'Indexing failed: $e';
      MossLog().log('job', indexStatus, level: 'error');
      unawaited(
        MossNotifications().showJobFailed(
          'Indexing failed',
          'Open Moss to retry. Progress so far is saved.',
        ),
      );
    } finally {
      indexing = false;
      notifyListeners();
    }
  }

  void pauseIndex() => _indexPaused = true;
  void stopIndex() => _indexStop = true;

  void _finalizeScan(
    Map<String, List<String>> byHash,
    Map<String, List<(String, int)>> byDims,
  ) {
    duplicateGroups = [];
    duplicateIds.clear();
    similarIds.clear();
    for (final group in byHash.values) {
      if (group.length > 1) {
        duplicateGroups.add(group);
        duplicateIds.addAll(group);
      }
    }
    for (final group in byDims.values) {
      if (group.length < 2) continue;
      group.sort((a, b) => a.$2.compareTo(b.$2));
      // Each item only needs one match, so its nearest neighbours suffice.
      for (var i = 1; i < group.length; i++) {
        final a = group[i - 1], b = group[i];
        if (a.$2 > 0 && b.$2 / a.$2 <= 1.15) {
          similarIds.addAll([a.$1, b.$1]);
        }
      }
    }
    // Exact duplicates are not "similar" — keep the groups distinct.
    similarIds.removeAll(duplicateIds);
  }

  AssetEntity? byId(String id) {
    for (final a in timeline?.resident ?? const <AssetEntity>[]) {
      if (a.id == id) return a;
    }
    for (final a in assets) {
      if (a.id == id) return a;
    }
    return null;
  }

  // ----- trash -----

  Future<bool> moveToTrash(AssetEntity asset) async =>
      await moveManyToTrash([asset]) == 1;
  Future<bool> _legacyTrash(AssetEntity asset) async {
    if (Vault.blocked.contains('trash')) return false;
    File? file;
    try {
      file = await asset.loadFile();
    } catch (_) {
      return false;
    }
    if (file == null) return false;
    int size = sizes[asset.id] ?? 0;
    try {
      size = await file.length();
    } catch (_) {}
    final dir = await _trashDir();
    final ext = _extensionOf(asset.title ?? 'photo.jpg');
    final dest = File(
      '${dir.path}/${asset.id}_${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    try {
      await file.copy(dest.path);
      if (await dest.length() != await file.length()) return false;
    } catch (_) {
      return false;
    }
    trash.insert(
      0,
      TrashItem(
        id: dest.uri.pathSegments.last,
        title: asset.title ?? 'Photo',
        isVideo: asset.type == AssetType.video,
        deletedAt: DateTime.now(),
        filePath: dest.path,
        width: asset.width,
        height: asset.height,
        size: size,
        dateTakenMs: asset.createDateTime.millisecondsSinceEpoch,
      ),
    );
    await _saveTrash();
    List<String> deleted;
    try {
      deleted = await PhotoManager.editor.deleteWithIds([asset.id]);
    } catch (_) {
      notifyListeners();
      return false;
    }
    if (!deleted.contains(asset.id)) {
      trash.removeWhere((t) => t.filePath == dest.path);
      await _saveTrash();
      await dest.delete().catchError((_) => dest);
      return false;
    }
    assets.removeWhere((a) => a.id == asset.id);
    _albumsSummary = null;
    favourites.remove(asset.id);
    selected.remove(asset.id);
    _pinned.remove(asset.id);
    await _saveFavourites();
    notifyListeners();
    return true;
  }

  Future<int> moveManyToTrash(List<AssetEntity> items) async {
    if (items.isEmpty) return 0;
    if (Platform.isAndroid &&
        int.parse(await PhotoManager.systemVersion()) >= 30) {
      final Set<String> ids;
      try {
        ids = (await PhotoManager.editor.android.moveToTrash(items)).toSet();
      } catch (_) {
        return 0;
      }
      await _removed(ids);
      return ids.length;
    }
    var count = 0;
    for (final a in items) {
      if (await _legacyTrash(a)) count++;
    }
    if (count > 0) scheduleRefresh();
    return count;
  }

  Future<Set<String>> _deleteBatch(List<AssetEntity> items) async {
    if (items.isEmpty) return {};
    final ids = items.map((a) => a.id).toSet();
    final deleted = await PhotoManager.editor.deleteWithIds(ids.toList());
    return ids.intersection(deleted.toSet());
  }

  Future<int> deletePermanently(List<AssetEntity> items) async {
    try {
      final ids = await _deleteBatch(items);
      await _removed(ids);
      return ids.length;
    } catch (_) {
      return 0;
    }
  }

  Future<bool> restoreFromTrash(TrashItem item) async {
    final f = File(item.filePath);
    if (!await f.exists()) return false;
    try {
      late AssetEntity saved;
      if (item.isVideo) {
        saved = await PhotoManager.editor.saveVideo(
          f,
          title: item.title,
          creationDate: DateTime.fromMillisecondsSinceEpoch(item.dateTakenMs),
        );
      } else {
        saved = await PhotoManager.editor.saveImageWithPath(
          f.path,
          title: item.title,
          creationDate: DateTime.fromMillisecondsSinceEpoch(item.dateTakenMs),
        );
      }
      if (!await _verified(f, saved)) return false;
      _added(saved);
    } catch (_) {
      return false;
    }
    await f.delete().catchError((_) => f);
    trash.removeWhere((t) => t.id == item.id);
    await _saveTrash();
    notifyListeners();
    return true;
  }

  Future<void> deleteTrashItemPermanently(TrashItem item) async {
    await File(item.filePath).delete().catchError((_) => File(item.filePath));
    trash.removeWhere((t) => t.id == item.id);
    await _saveTrash();
    notifyListeners();
  }

  Future<void> emptyTrash() async {
    for (final t in trash) {
      await File(t.filePath).delete().catchError((_) => File(t.filePath));
    }
    trash.clear();
    await _saveTrash();
    notifyListeners();
  }

  // ----- locked folder -----

  String _pinHashOf(String pin) =>
      sha256.convert(utf8.encode('moss-pin:$pin')).toString();

  Future<void> setPin(String pin) async {
    _pinHash = _pinHashOf(pin);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('moss_pin_hash', _pinHash!);
    notifyListeners();
  }

  int _misses = 0;
  final Stopwatch _pinClock = Stopwatch()..start();
  int _retryAfter = 0;
  bool verifyPin(String pin) {
    if (_pinClock.elapsedMilliseconds < _retryAfter) return false;
    if (_pinHash == _pinHashOf(pin)) {
      _misses = 0;
      return true;
    }
    if (++_misses >= 5) {
      _retryAfter = _pinClock.elapsedMilliseconds + 30000;
      _misses = 0;
    }
    return false;
  }

  Future<bool> lockAsset(AssetEntity asset) async =>
      await lockMany([asset]) == 1;
  bool _locking = false;
  Future<int> lockMany(List<AssetEntity> items) async {
    if (_locking ||
        !hasPin ||
        Vault.blocked.contains('locked') ||
        items.isEmpty)
      return 0;
    _locking = true;
    final staged = <String, LockedItem>{};
    bool indexed = false;
    Future<void> discard(Iterable<LockedItem> entries) async {
      for (final entry in entries) {
        final f = File(entry.filePath);
        await f.delete().catchError((_) => f);
      }
    }

    try {
      final dir = await _lockedDir();
      for (final asset in items) {
        if (staged.containsKey(asset.id)) continue;
        final file = await asset.loadFile();
        if (file == null) throw StateError('Missing original');
        final size = await file.length();
        final ext = _extensionOf(asset.title ?? 'photo.jpg');
        final dest = File(
          '${dir.path}/${asset.id}_${DateTime.now().microsecondsSinceEpoch}$ext.moss',
        );
        // Native seal authenticates the complete stream and verifies its length.
        await Vault.seal(file, dest);
        staged[asset.id] = LockedItem(
          id: dest.uri.pathSegments.last,
          title: asset.title ?? 'Photo',
          isVideo: asset.type == AssetType.video,
          lockedAt: DateTime.now(),
          filePath: dest.path,
          width: asset.width,
          height: asset.height,
          size: size,
          dateTakenMs: asset.createDateTime.millisecondsSinceEpoch,
        );
      }
      locked.insertAll(0, staged.values);
      await _saveLocked();
      indexed = true;
      final ids = await _deleteBatch(items);
      final cancelled = staged.entries
          .where((e) => !ids.contains(e.key))
          .map((e) => e.value)
          .toSet();
      if (cancelled.isNotEmpty) {
        locked.removeWhere(cancelled.contains);
        await _saveLocked();
        await discard(cancelled);
      }
      for (final id in ids) {
        notes.remove(id);
      }
      if (ids.isNotEmpty) await _saveNotes();
      await _removed(ids);
      return ids.length;
    } catch (_) {
      // After a platform error, deletion status is unknown. Keep indexed copies.
      if (!indexed) {
        locked.removeWhere(staged.values.contains);
        await discard(staged.values);
      }
      return 0;
    } finally {
      _locking = false;
      notifyListeners();
    }
  }

  Future<void> privateAlbum(LockedItem item, String name) async {
    final i = locked.indexOf(item);
    if (i < 0) return;
    locked[i] = LockedItem.fromJson({...item.toJson(), 'album': name});
    await _saveLocked();
    notifyListeners();
  }

  Future<void> capturePrivate(File src) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final out = File('${(await _lockedDir()).path}/$id.jpg.moss');
    await Vault.seal(src, out);
    final now = DateTime.now();
    locked.insert(
      0,
      LockedItem(
        id: id,
        title: 'Moss_$id.jpg',
        isVideo: false,
        lockedAt: now,
        filePath: out.path,
        width: 0,
        height: 0,
        size: await src.length(),
        dateTakenMs: now.millisecondsSinceEpoch,
      ),
    );
    await _saveLocked();
    notifyListeners();
  }

  Future<void> migrateLegacy() async {
    for (final item in locked.toList()) {
      if (item.filePath.endsWith('.moss')) continue;
      final src = File(item.filePath), out = File('${item.filePath}.moss');
      await Vault.seal(src, out);
      final index = locked.indexOf(item);
      if (index < 0) continue;
      locked[index] = LockedItem.fromJson({
        ...item.toJson(),
        'filePath': out.path,
      });
      await _saveLocked();
      await src.delete();
      notifyListeners();
    }
  }

  Future<void> restoreArchive(String path, String password) async {
    final dir = await (await _lockedDir()).createTemp('transfer');
    late List<LockedItem> imported;
    try {
      final raw = await Vault.channel.invokeMethod<String>('restore', {
        'path': path,
        'out': dir.path,
        'password': password,
      });
      final entries = jsonDecode(raw!) as List;
      imported = [
        for (var i = 0; i < entries.length; i++)
          LockedItem.fromJson({
            ...entries[i] as Map<String, dynamic>,
            'filePath': '${dir.path}/$i.moss',
            'id': '${dir.path}/$i',
            'title': (entries[i]['title'] as String)
                .split(RegExp(r'[/\\]'))
                .last,
          }),
      ];
    } catch (_) {
      await dir.delete(recursive: true);
      rethrow;
    }
    locked.addAll(imported);
    await _saveLocked();
    notifyListeners();
  }

  Future<bool> unlockAsset(LockedItem item) async {
    final original = File(item.filePath);
    if (!await original.exists()) return false;
    File? temp;
    try {
      final f = await Vault.open(original);
      if (f.path != original.path) temp = f;
      late AssetEntity saved;
      if (item.isVideo) {
        saved = await PhotoManager.editor.saveVideo(
          f,
          title: item.title,
          creationDate: DateTime.fromMillisecondsSinceEpoch(item.dateTakenMs),
        );
      } else {
        saved = await PhotoManager.editor.saveImageWithPath(
          f.path,
          title: item.title,
          creationDate: DateTime.fromMillisecondsSinceEpoch(item.dateTakenMs),
        );
      }
      if (!await _verified(f, saved)) return false;
      _added(saved);
    } catch (_) {
      return false;
    } finally {
      await temp?.delete();
    }
    await original.delete().catchError((_) => original);
    locked.removeWhere((t) => t.id == item.id);
    await _saveLocked();
    notifyListeners();
    return true;
  }

  Future<void> deleteLockedItemPermanently(LockedItem item) async {
    await File(item.filePath).delete().catchError((_) => File(item.filePath));
    locked.removeWhere((t) => t.id == item.id);
    await _saveLocked();
    notifyListeners();
  }

  // ----- filters / sort setters -----

  void setSort(SortMode s) {
    sort = s;
    _updateQuery();
    if (timeline == null && s == SortMode.sizeLarge) {
      unawaited(ensureSizes());
    }
  }

  void setChip(MossFilter c) {
    chip = c;
    _updateQuery();
  }

  void setMonthFilter(int? year, int? month) {
    filterYear = year;
    filterMonth = month;
    filterDay = null;
    _updateQuery();
  }

  void setDayFilter(DateTime? day) {
    if (day == null) {
      filterYear = null;
      filterMonth = null;
      filterDay = null;
    } else {
      filterYear = day.year;
      filterMonth = day.month;
      filterDay = day.day;
    }
    _updateQuery();
  }

  void setMinSize(int? bytes) {
    minSizeBytes = bytes;
    _updateQuery();
    if (timeline == null && bytes != null) unawaited(ensureSizes());
  }

  void clearFilters() {
    filterYear = null;
    filterMonth = null;
    filterDay = null;
    minSizeBytes = null;
    chip = MossFilter.all;
    _updateQuery();
  }

  bool get hasActiveFilters =>
      chip != MossFilter.all ||
      filterYear != null ||
      filterMonth != null ||
      filterDay != null ||
      minSizeBytes != null;

  void setColumns(int c) {
    columns = c.clamp(3, 7);
    unawaited(
      SharedPreferences.getInstance().then(
        (p) => p.setInt('moss_columns', columns),
      ),
    );
    notifyListeners();
  }

  Future<void> setPhotosView(MossView v) async {
    photosView = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('moss_photos_view', v.name);
  }

  Future<void> setFolderView(MossView v) async {
    folderView = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('moss_folder_view', v.name);
  }

  Map<String, AssetEntity> get _pinned => selection.pinned;
  void selectRange(Iterable<AssetEntity> range, {bool remove = false}) {
    for (final a in range) {
      if (remove) {
        selected.remove(a.id);
        _pinned.remove(a.id);
      } else {
        selected.add(a.id);
        _pinned[a.id] = a;
      }
    }
    notifyListeners();
  }

  void toggleSelect(String id, [AssetEntity? item]) {
    if (selected.contains(id)) {
      selected.remove(id);
      _pinned.remove(id);
    } else {
      selected.add(id);
      final entity = item ?? byId(id);
      if (entity != null) _pinned[id] = entity;
    }
    notifyListeners();
  }

  void clearSelection() {
    _pinned.clear();
    selected.clear();
    notifyListeners();
  }

  List<AssetEntity> get selectedAssets => [
    for (final id in selected)
      if ((_pinned[id] ?? byId(id)) case final a?) a,
  ];

  bool get hasIndexedText =>
      notes.values.any((fields) => (fields['index'] ?? []).any((v) => v.trim().isNotEmpty));

  /// Search by name, folder, type word, or date ("2026-10", "Oct 2026").
  List<AssetEntity> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    final monthNames = [
      'january',
      'february',
      'march',
      'april',
      'may',
      'june',
      'july',
      'august',
      'september',
      'october',
      'november',
      'december',
    ];
    int? qYear;
    int? qMonth;
    final ym = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(q);
    if (ym != null) {
      qYear = int.tryParse(ym.group(1)!);
      qMonth = int.tryParse(ym.group(2)!);
    } else {
      for (var i = 0; i < monthNames.length; i++) {
        if (q.contains(monthNames[i])) {
          qMonth = i + 1;
          final y = RegExp(r'(\d{4})').firstMatch(q);
          if (y != null) qYear = int.tryParse(y.group(1)!);
          break;
        }
      }
    }
    return assets.where((a) {
      final memo = notes[a.id]?.values.expand((v) => v).join(' ').toLowerCase();
      if (memo != null && q.split(' ').every(memo.contains)) return true;
      final title = (a.title ?? '').toLowerCase();
      final folder = folderOf(a).toLowerCase();
      if (title.contains(q) || folder.contains(q)) return true;
      if (q == 'photo' || q == 'photos' || q == 'image') {
        return a.type == AssetType.image;
      }
      if (q == 'video' || q == 'videos') {
        return a.type == AssetType.video;
      }
      if (q == 'screenshot' || q == 'screenshots') return _isScreenshot(a);
      if (qYear != null) {
        if (a.createDateTime.year != qYear) return false;
        if (qMonth != null && a.createDateTime.month != qMonth) {
          return false;
        }
        return true;
      }
      if (qMonth != null) return a.createDateTime.month == qMonth;
      return false;
    }).toList();
  }

  // ----- helpers -----

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  static String formatMonthYear(int year, int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[month - 1]} $year';
  }

  String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return '.jpg';
    final ext = name.substring(dot).toLowerCase();
    if (ext.length > 5) return '.jpg';
    return ext;
  }
}

/// One file queued for hashing in the duplicates scan.
class _ScanEntry {
  const _ScanEntry({
    required this.id,
    required this.asset,
    required this.size,
    required this.dims,
  });

  final String id;
  final AssetEntity asset;
  final int size;
  final String dims;
}

// Secondary tools request their catalog explicitly. Decode platform responses
// in a worker and release the catalog when returning to the paged timeline.
Future<List<AssetEntity>> _catalog(RootIsolateToken token) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  final count = await PhotoManager.getAssetCount();
  final result = <AssetEntity>[];
  for (int i = 0; i < count; i += 512) {
    result.addAll(
      await PhotoManager.getAssetListRange(
        start: i,
        end: math.min(i + 512, count),
      ),
    );
  }
  return result;
}
