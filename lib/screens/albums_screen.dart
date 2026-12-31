import 'profile_screen.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../widgets.dart';
import 'viewer_screen.dart';
import 'workbench.dart';

class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key, required this.onGoToPhotos});

  final VoidCallback onGoToPhotos;

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final scheme = Theme.of(context).colorScheme;
    // Counts, covers and grouping are cached in the provider and only
    // recomputed when the catalog changes (Phase 1).
    final summary = gallery.albumsSummary;
    final videos = summary.videos;
    final covers = summary.covers;
    final folders = summary.folders;
    final months = summary.months;

    final scale = MediaQuery.textScalerOf(context).scale(14);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Albums'),
        actions: [
          IconButton(
            tooltip: 'New album',
            icon: const Icon(Icons.add),
            onPressed: () => _newAlbum(context, gallery),
          ),
          const SettingsButton(),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (type, icon, count) in [
                          (
                            MossFilter.favourites,
                            Icons.favorite_rounded,
                            gallery.favourites.length,
                          ),
                          (
                            MossFilter.videos,
                            Icons.play_circle_fill_rounded,
                            videos,
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Material(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  gallery.clearFilters();
                                  gallery.setChip(type);
                                  onGoToPhotos();
                                },
                                child: Container(
                                  constraints: BoxConstraints(
                                    minWidth:
                                        (MediaQuery.sizeOf(context).width -
                                            48) /
                                        3,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        icon,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        type.label,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: scheme.onPrimaryContainer,
                                            ),
                                      ),
                                      Text(
                                        '$count',
                                        style: TextStyle(
                                          color: scheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Material(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: months.isEmpty
                                  ? null
                                  : () => _byMonth(context, gallery, months),
                              child: Container(
                                constraints: BoxConstraints(
                                  minWidth:
                                      (MediaQuery.sizeOf(context).width - 48) /
                                      3,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 14,
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.calendar_month_outlined,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'By month',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: scheme.onPrimaryContainer,
                                          ),
                                    ),
                                    Text(
                                      '${months.length}',
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.auto_stories),
                    title: const Text('Albums, tags & journal'),
                    subtitle: const Text('Browse by collection or date'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => pushMoss(context, const Notebooks()),
                  ),
                  if (gallery.customAlbums.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Moss albums',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final name in gallery.customAlbums)
                          ActionChip(
                            avatar: const Icon(
                              Icons.photo_album_outlined,
                              size: 18,
                            ),
                            label: Text(name),
                            onPressed: () => pushMoss(
                              context,
                              _CustomAlbumView(name: name),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Folders',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _newAlbum(context, gallery),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New album'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (folders.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No folders available.'),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
                mainAxisExtent:
                    (MediaQuery.sizeOf(context).width - 44) * .43 +
                    scale * 2.3 +
                    22,
              ),
              itemCount: folders.length,
              itemBuilder: (_, i) {
                final f = folders[i];
                void open() => pushMoss(context, _FolderView(folder: f.key));
                return InkWell(
                  onTap: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SizedBox.expand(
                          child: AssetThumb(
                            asset: covers[f.key]!,
                            size: 160,
                            borderRadius: 18,
                            onTap: open,
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        f.key,
                        style: Theme.of(context).textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${f.value} items',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _byMonth(
    BuildContext context,
    GalleryProvider gallery,
    List<MapEntry<(int, int), int>> months,
  ) {
    // Months grouped by year (Phase 4).
    final years = <int, List<MapEntry<(int, int), int>>>{};
    for (final e in months) {
      years.putIfAbsent(e.key.$1, () => []).add(e);
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final year in years.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  '${year.key}',
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
              for (final e in year.value)
                ListTile(
                  title: Text(
                    GalleryProvider.formatMonthYear(e.key.$1, e.key.$2),
                  ),
                  trailing: Text('${e.value}'),
                  onTap: () {
                    Navigator.pop(sheet);
                    gallery.clearFilters();
                    gallery.setMonthFilter(e.key.$1, e.key.$2);
                    onGoToPhotos();
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _newAlbum(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('New album'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Album name',
            hintText: 'e.g. Holiday 2026',
          ),
          onSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || !context.mounted) return;
    final created = await gallery.createCustomAlbum(name);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          created
              ? 'Album "${name.trim()}" created. Select photos and use '
                    'Add to album to fill it.'
              : 'That album already exists.',
        ),
      ),
    );
  }
}

/// A user-created Moss album (collection, not a device folder).
class _CustomAlbumView extends StatelessWidget {
  const _CustomAlbumView({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final items = gallery.assets
        .where((a) => (gallery.notes[a.id]?['album'] ?? []).contains(name))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No photos yet. Select photos in the grid, open More, '
                  'and choose Add to album.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) => AssetThumb(
                asset: items[i],
                size: 100,
                borderRadius: 0,
                isFavourite: gallery.isFavourite(items[i].id),
                onTap: () => pushMoss(
                  context,
                  ViewerScreen(items: items, initialIndex: i),
                ),
              ),
            ),
    );
  }
}

/// One device folder: grid / compact grid / list, long-press to select,
/// multi-select bar with Copy / Move / Delete / Favourite / Lock / Share.
class _FolderView extends StatelessWidget {
  const _FolderView({required this.folder});

  final String folder;

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final items = gallery.assets
        .where((a) => gallery.folderOf(a) == folder)
        .toList();
    final selecting = gallery.selected.isNotEmpty;
    final view = gallery.folderView;

    Widget gridBody() {
      switch (view) {
        case MossView.list:
          return ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final a = items[i];
              return AssetListRow(
                asset: a,
                selected: gallery.selected.contains(a.id),
                onTap: () => _tap(context, gallery, items, i),
                onLongPress: () => gallery.toggleSelect(a.id),
              );
            },
          );
        case MossView.compact:
          return GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final a = items[i];
              return AssetThumb(
                asset: a,
                size: 80,
                borderRadius: 0,
                selected: gallery.selected.contains(a.id),
                isFavourite: gallery.isFavourite(a.id),
                onTap: () => _tap(context, gallery, items, i),
                onLongPress: () => gallery.toggleSelect(a.id),
              );
            },
          );
        case MossView.grid:
          return GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
            ),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final a = items[i];
              return AssetThumb(
                asset: a,
                size: 100,
                borderRadius: 0,
                selected: gallery.selected.contains(a.id),
                isFavourite: gallery.isFavourite(a.id),
                onTap: () => _tap(context, gallery, items, i),
                onLongPress: () => gallery.toggleSelect(a.id),
              );
            },
          );
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Clear selection',
                onPressed: gallery.clearSelection,
              )
            : null,
        title: Text(selecting ? '${gallery.selected.length} selected' : folder),
        actions: [
          PopupMenuButton<MossView>(
            icon: Icon(switch (view) {
              MossView.grid => Icons.grid_view,
              MossView.compact => Icons.view_comfy,
              MossView.list => Icons.view_list,
            }),
            tooltip: 'View: ${view.label}',
            onSelected: (v) => gallery.setFolderView(v),
            itemBuilder: (_) => [
              for (final v in MossView.values)
                PopupMenuItem(
                  value: v,
                  child: Row(
                    children: [
                      Icon(
                        view == v
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(v.label),
                    ],
                  ),
                ),
            ],
          ),
          const ThemeModeButton(),
        ],
      ),
      bottomNavigationBar: selecting ? const SelectionActionBar() : null,
      body: items.isEmpty
          ? const Center(child: Text('No items in this folder.'))
          : Column(children: [Expanded(child: gridBody())]),
    );
  }

  void _tap(
    BuildContext context,
    GalleryProvider gallery,
    List<AssetEntity> items,
    int i,
  ) {
    final a = items[i];
    if (gallery.selected.isNotEmpty) {
      gallery.toggleSelect(a.id);
    } else {
      pushMoss(context, ViewerScreen(items: items, initialIndex: i));
    }
  }
}
