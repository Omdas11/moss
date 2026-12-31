import 'meadow.dart';
import 'profile_screen.dart';
import '../theme.dart';
import '../providers/timeline.dart';
import 'paged_grid.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../widgets.dart';
import 'viewer_screen.dart';

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  final _scroll = ScrollController();
  final _touches = <int, Offset>{};
  double? _distance;
  GridMetrics? _grid;
  bool _headerVisible = true;
  double _lastOffset = 0;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final offset = _scroll.offset;
    final delta = offset - _lastOffset;
    _lastOffset = offset;
    if (offset <= 40 && !_headerVisible) {
      setState(() => _headerVisible = true);
    } else if (delta > 10 && offset > 120 && _headerVisible) {
      setState(() => _headerVisible = false);
    } else if (delta < -10 && !_headerVisible) {
      setState(() => _headerVisible = true);
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _pinch(PointerMoveEvent e, GalleryProvider g) {
    _touches[e.pointer] = e.position;
    if (_touches.length != 2 || g.photosView == MossView.list) return;
    final d = (_touches.values.first - _touches.values.last).distance;
    _distance ??= d;
    if (d < 1 || (d / _distance! - 1).abs() < .23) return;
    final lanes = [3, 4, 5, 7]
        .where(
          (n) => (MediaQuery.sizeOf(context).width - 2 * (n - 1)) / n >= 48,
        )
        .toList();
    if (lanes.isEmpty) return;
    final previous = _grid?.lanes ?? g.columns;
    final next =
        lanes[(lanes.indexOf(previous) + (d > _distance! ? -1 : 1)).clamp(
          0,
          lanes.length - 1,
        )];
    _distance = d;
    if (previous == next) return;
    final old = _grid;
    final y = _scroll.offset;
    final start =
        _scroll.position.maxScrollExtent +
        _scroll.position.viewportDimension -
        (old?.extent ?? 0);
    if (g.photosView != MossView.grid) g.setPhotosView(MossView.grid);
    g.setColumns(next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || old == null || _grid == null || y < start)
        return;
      final i = old.dayIndex(y - start);
      if (i < 0 || i >= _grid!.days.length) return;
      final row = ((y - start - old.days[i].offset - old.heading) / old.tile)
          .clamp(0.0, double.infinity);
      final target =
          start +
          _grid!.days[i].offset +
          _grid!.heading +
          row * previous / next * _grid!.tile;
      _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  Timeline _local(List<AssetEntity> items) {
    final days = <DateTime, int>{};
    for (final a in items) {
      final date = DateUtils.dateOnly(a.createDateTime);
      days[date] = (days[date] ?? 0) + 1;
    }
    return Timeline(
      count: items.length,
      days: days,
      read: (a, b) async => items.sublist(a, b),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gallery = context.read<GalleryProvider>();
    context.select<GalleryProvider, Object>(
      (g) => (
        g.timeline,
        g.permission,
        g.permissionPermanentlyDenied,
        g.loading,
        g.error,
        g.columns,
        g.photosView,
        g.chip,
        g.sort,
        g.filterYear,
        g.filterMonth,
        g.filterDay,
        g.minSizeBytes,
        g.homeFolderMode,
        g.selectedHomeFolders.length,
        g.selected.isNotEmpty,
        g.timeline == null ? g.assets.length : 0,
      ),
    );
    final timeline = gallery.timeline;
    final empty = timeline == null
        ? gallery.assets.isEmpty
        : timeline.count == 0;
    final scheme = Theme.of(context).colorScheme;

    final selecting = gallery.selected.isNotEmpty;
    final view = gallery.photosView;
    Widget body;
    if (!gallery.hasPermission) {
      body = _PermissionPrompt(
        onAllow: gallery.requestPermission,
        showSettings:
            gallery.permission == PermissionState.denied ||
            gallery.permission == PermissionState.restricted ||
            gallery.permissionPermanentlyDenied,
        onOpenSettings: gallery.openSettings,
      );
    } else if (gallery.error != null && empty) {
      body = _LoadErrorView(message: gallery.error!, onRetry: gallery.refresh);
    } else if (gallery.loading && empty) {
      body = const Column(
        children: [
          SizedBox(height: 24),
          LinearProgressIndicator(),
          SizedBox(height: 12),
          Text('Loading your photos…'),
        ],
      );
    } else if (empty && gallery.homeFoldersActive && !gallery.hasActiveFilters) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_off_outlined, size: 48),
              const SizedBox(height: 16),
              Text(
                gallery.homeFolderMode == HomeFolderMode.camera
                    ? 'No photos in the Camera folder yet. '
                          'Other folders are hidden on the home grid.'
                    : 'No photos in the selected folders. '
                          'Other folders are hidden on the home grid.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    gallery.setHomeFolderMode(HomeFolderMode.all),
                child: const Text('Show all folders'),
              ),
              TextButton(
                onPressed: () => showHomeFoldersSheet(context, gallery),
                child: const Text('Choose folders'),
              ),
            ],
          ),
        ),
      );
    } else if (empty && !gallery.hasActiveFilters) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 220,
              height: 56,
              child: Meadow(animate: false),
            ),
            const SizedBox(height: 16),
            const Text('No photos or videos found on this device.'),
            TextButton(
              onPressed: gallery.refresh,
              child: const Text('Refresh'),
            ),
          ],
        ),
      );
    } else {
      final source = timeline ?? _local(gallery.filteredAssets);
      final width = MediaQuery.sizeOf(context).width;
      final columns = gallery.columns == 7 && width < 348 ? 5 : gallery.columns;
      final m = GridMetrics(
        source,
        view,
        columns,
        width,
        MediaQuery.textScalerOf(context).scale(15),
      );
      _grid = m;
      body = Listener(
        onPointerDown: (e) => _touches[e.pointer] = e.position,
        onPointerMove: (e) => _pinch(e, gallery),
        onPointerUp: (e) {
          _touches.remove(e.pointer);
          _distance = null;
        },
        onPointerCancel: (e) {
          _touches.remove(e.pointer);
          _distance = null;
        },
        child: Stack(
          children: [
            CustomScrollView(
              controller: _scroll,
              slivers: [
                if (gallery.error != null)
                  SliverToBoxAdapter(
                    child: ListTile(
                      title: const Text('Some photos could not be loaded'),
                      trailing: TextButton(
                        onPressed: gallery.refresh,
                        child: const Text('Retry'),
                      ),
                    ),
                  ),
                if (gallery.homeFoldersActive)
                  SliverToBoxAdapter(
                    child: ListTile(
                      leading: Icon(
                        Icons.folder_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(gallery.homeFolderLabel),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          TextButton(
                            onPressed: () =>
                                showHomeFoldersSheet(context, gallery),
                            child: const Text('Change'),
                          ),
                          TextButton(
                            onPressed: () => gallery.setHomeFolderMode(
                              HomeFolderMode.all,
                            ),
                            child: const Text('Show all'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (gallery.hasActiveFilters)
                  SliverToBoxAdapter(
                    child: ListTile(
                      leading: Icon(Icons.tune, color: scheme.primary),
                      title: Text(
                        [
                          if (gallery.chip != MossFilter.all)
                            gallery.chip.label,
                          if (gallery.filterYear != null)
                            GalleryProvider.formatMonthYear(
                              gallery.filterYear!,
                              gallery.filterMonth ?? 1,
                            ),
                          if (gallery.minSizeBytes != null)
                            '${GalleryProvider.formatBytes(gallery.minSizeBytes!)}+',
                        ].join(' · '),
                      ),
                      trailing: TextButton(
                        onPressed: gallery.clearFilters,
                        child: const Text('Clear'),
                      ),
                    ),
                  ),
                if (gallery.memoryCount > 0 && !selecting)
                  SliverToBoxAdapter(
                    child: _Memories(
                      gallery,
                      () => _openMemories(context, gallery),
                      key: ObjectKey(source),
                    ),
                  ),
                if (source.count == 0)
                  const SliverFillRemaining(
                    child: Center(
                      child: Text('Nothing matches these filters.'),
                    ),
                  )
                else
                  GridReveal(passthrough: PagedGrid(m), lanes: m.lanes),
              ],
            ),
            Positioned.fill(child: GridOverlay(m, _scroll)),
          ],
        ),
      );
    }
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: (!_headerVisible && !selecting)
                ? const SizedBox(width: double.infinity, height: 0)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
                    child: Row(
              children: [
                if (selecting) ...[
                  IconButton(
                    tooltip: 'Clear selection',
                    icon: const Icon(Icons.close),
                    onPressed: gallery.clearSelection,
                  ),
                  Expanded(
                    child: Selector<GalleryProvider, int>(
                      selector: (_, g) => g.selected.length,
                      builder: (context, n, _) => Text(
                        '$n selected',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ] else ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .34,
                    ),
                    child: const Text(
                      'Moss',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MossStyle.wordmark,
                    ),
                  ),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'Sort, filter and view',
                    icon: Badge(
                      isLabelVisible: gallery.hasActiveFilters || gallery.homeFoldersActive,
                      child: const Icon(Icons.tune_rounded),
                    ),
                    onSelected: (value) {
                      if (value == 'sort') {
                        _showSortMenu(context, gallery);
                      } else if (value == 'filter') {
                        _showFilterSheet(context, gallery);
                      } else if (value == 'folders') {
                        showHomeFoldersSheet(context, gallery);
                      } else {
                        gallery.setPhotosView(MossView.values.byName(value));
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'sort',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.sort_rounded),
                          title: Text('Sort by'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'filter',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.filter_alt_outlined),
                          title: Text('Filter'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'folders',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.folder_outlined),
                          title: Text('Home folders'),
                        ),
                      ),
                      const PopupMenuDivider(),
                      for (final v in MossView.values)
                        CheckedPopupMenuItem(
                          value: v.name,
                          checked: view == v,
                          child: Text(v.label),
                        ),
                    ],
                  ),
                  const SettingsButton(fromPhotos: true),
                ],
                      ],
                    ),
                  ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Future<void> _openMemories(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    final items = await gallery.loadMemories();
    if (!context.mounted || items.isEmpty) return;
    pushMoss(
      context,
      ViewerScreen(
        items: items,
        initialIndex: 0,
        title: 'On this day',
        slideshow: true,
      ),
    );
  }

  void _showSortMenu(BuildContext context, GalleryProvider gallery) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Sort by',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            for (final s in SortMode.values)
              ListTile(
                leading: Icon(
                  gallery.sort == s
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(s.label),
                onTap: () {
                  gallery.setSort(s);
                  Navigator.of(ctx).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showFilterSheet(BuildContext context, GalleryProvider gallery) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Filter',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in MossFilter.values)
                    ChoiceChip(
                      label: Text(f.label),
                      selected: gallery.chip == f,
                      onSelected: (_) {
                        gallery.setChip(f);
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Month',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: const Text('Any month'),
                    onPressed: () {
                      gallery.setMonthFilter(null, null);
                      Navigator.of(ctx).pop();
                    },
                  ),
                  for (final m in gallery.availableMonths.take(12))
                    ActionChip(
                      label: Text(GalleryProvider.formatMonthYear(m.$1, m.$2)),
                      onPressed: () {
                        gallery.setMonthFilter(m.$1, m.$2);
                        Navigator.of(ctx).pop();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Size', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('Any size'),
                    onPressed: () {
                      gallery.setMinSize(null);
                      Navigator.of(ctx).pop();
                    },
                  ),
                  ActionChip(
                    label: const Text('Larger than 5 MB'),
                    onPressed: () {
                      gallery.setMinSize(5 * 1024 * 1024);
                      Navigator.of(ctx).pop();
                    },
                  ),
                  ActionChip(
                    label: const Text('Larger than 20 MB'),
                    onPressed: () {
                      gallery.setMinSize(20 * 1024 * 1024);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pull-down expandable header: logo, app name, photo/video counts,
/// total storage used, and a Memories teaser. Pulling down at the top
/// expands it; scrolling up collapses it.
/// Full-screen error when the library could not be loaded at all:
/// message + retry, never a blank screen.
class _LoadErrorView extends StatelessWidget {
  const _LoadErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            const Text(
              "Couldn't load your photos",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _PermissionPrompt extends StatelessWidget {
  const _PermissionPrompt({
    required this.onAllow,
    this.showSettings = false,
    this.onOpenSettings,
  });

  final VoidCallback onAllow;
  final bool showSettings;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MossLogo(size: 72),
            const SizedBox(height: 16),
            const Text(
              'Moss needs access to your photos',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              showSettings
                  ? 'Photo access was denied. Allow it again from system '
                        'settings — Moss still cannot see your photos until '
                        'then.'
                  : 'Your photos stay on your phone. Moss is fully offline — '
                        'nothing is uploaded anywhere.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onAllow,
              child: const Text('Allow photo access'),
            ),
            if (showSettings && onOpenSettings != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onOpenSettings,
                child: const Text('Open settings'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class GridReveal extends StatelessWidget {
  const GridReveal({required this.passthrough, required this.lanes, super.key});
  final Widget passthrough;
  final int lanes;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(lanes),
    tween: Tween(begin: .7, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 170,
    ),
    builder: (_, value, child) => SliverOpacity(opacity: value, sliver: child),
    child: passthrough,
  );
}

class _Memories extends StatefulWidget {
  const _Memories(this.gallery, this.open, {super.key});
  final GalleryProvider gallery;
  final VoidCallback open;
  @override
  State<_Memories> createState() => _MemoriesState();
}

class _MemoriesState extends State<_Memories> {
  late final Future<List<AssetEntity>> _covers = widget.gallery.timeline == null
      ? Future.value(widget.gallery.memories.take(6).toList())
      : Timeline.byIds(widget.gallery.timeline!.memoryIds.take(6).toList());
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      color: c.secondaryContainer,
      child: Row(
        children: [
          SizedBox.square(
            dimension: 72,
            child: FutureBuilder<List<AssetEntity>>(
              future: _covers,
              builder: (_, s) {
                final items = s.data ?? [];
                return PageView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) => AssetThumb(
                    asset: items[i],
                    size: 72,
                    borderRadius: MossStyle.radius,
                    onTap: widget.open,
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: ListTile(
              title: const Text('On this day'),
              subtitle: Text('${widget.gallery.memoryCount} memories'),
              trailing: const Icon(Icons.play_circle_outline_rounded),
              onTap: widget.open,
            ),
          ),
        ],
      ),
    );
  }
}
