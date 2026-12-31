import 'profile_screen.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../widgets.dart';
import 'collage_screen.dart';
import 'duplicates_screen.dart';
import 'locked_screen.dart';
import 'trash_screen.dart';
import 'viewer_screen.dart';

class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key, required this.onGoToPhotos});

  final VoidCallback onGoToPhotos;

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final scheme = Theme.of(context).colorScheme;
    final videos = gallery.assets
        .where((a) => a.type == AssetType.video)
        .length;
    final screenshots = gallery.assets
        .where(
          (a) =>
              (a.relativePath ?? '').toLowerCase().contains('screenshot') ||
              (a.title ?? '').toLowerCase().contains('screenshot'),
        )
        .length;

    // Folders with counts.
    final covers = <String, AssetEntity>{};
    final folderCounts = <String, int>{};
    for (final a in gallery.assets) {
      final f = gallery.folderOf(a);
      covers.putIfAbsent(f, () => a);
      folderCounts[f] = (folderCounts[f] ?? 0) + 1;
    }
    final folders = folderCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Months with counts.
    final monthCounts = <(int, int), int>{};
    for (final a in gallery.assets) {
      final k = (a.createDateTime.year, a.createDateTime.month);
      monthCounts[k] = (monthCounts[k] ?? 0) + 1;
    }
    final months = monthCounts.entries.toList()
      ..sort(
        (a, b) => b.key.$1 != a.key.$1
            ? b.key.$1.compareTo(a.key.$1)
            : b.key.$2.compareTo(a.key.$2),
      );

    final scale = MediaQuery.textScalerOf(context).scale(14);
    final tools = <(IconData, String, VoidCallback)>[
      (
        Icons.copy_all_outlined,
        'Duplicates',
        () => pushMoss(context, const DuplicatesScreen()),
      ),
      (
        Icons.lock_outline_rounded,
        'Locked',
        () => pushMoss(context, const LockedScreen()),
      ),
      (
        Icons.delete_outline_rounded,
        'Trash',
        () => pushMoss(context, const TrashScreen()),
      ),
      (
        Icons.grid_view_rounded,
        'Collage',
        () => pushMoss(context, const CollageScreen()),
      ),
      (
        Icons.data_usage_rounded,
        'Storage',
        () => _showStorage(context, gallery),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Albums'),
        actions: const [SettingsButton()],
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
                          (
                            MossFilter.screenshots,
                            Icons.screenshot_rounded,
                            screenshots,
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Library tools',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (icon, label, open) in tools)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              avatar: Icon(icon, size: 18),
                              label: Text(label),
                              onPressed: open,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Folders',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: months.isEmpty
                            ? null
                            : () => showModalBottomSheet<void>(
                                context: context,
                                showDragHandle: true,
                                builder: (sheet) => SafeArea(
                                  child: ListView.builder(
                                    itemCount: months.length,
                                    itemBuilder: (_, i) {
                                      final e = months[i];
                                      return ListTile(
                                        title: Text(
                                          GalleryProvider.formatMonthYear(
                                            e.key.$1,
                                            e.key.$2,
                                          ),
                                        ),
                                        trailing: Text('${e.value}'),
                                        onTap: () {
                                          Navigator.pop(sheet);
                                          gallery.clearFilters();
                                          gallery.setMonthFilter(
                                            e.key.$1,
                                            e.key.$2,
                                          );
                                          onGoToPhotos();
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                        icon: const Icon(
                          Icons.calendar_month_outlined,
                          size: 18,
                        ),
                        label: const Text('By month'),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
                mainAxisExtent:
                    (MediaQuery.sizeOf(context).width - 44) * .43 +
                    scale * 2.3 +
                    14,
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

  void _showStorage(BuildContext context, GalleryProvider gallery) {
    gallery.ensureSizes();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (ctx, scroll) {
          return Consumer<GalleryProvider>(
            builder: (ctx, g, _) {
              final biggest = g.biggestFiles;
              return ListView(
                controller: scroll,
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Storage',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (g.sizesUnavailable)
                    TextButton(
                      onPressed: g.ensureSizes,
                      child: Text(g.storageSummary),
                    )
                  else
                    Text(g.storageSummary),
                  const SizedBox(height: 16),
                  const Text(
                    'Biggest files first',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final a in biggest)
                    ListTile(
                      leading: SizedBox(
                        width: 48,
                        height: 48,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image(
                            image: AssetEntityImageProvider(
                              a,
                              isOriginal: false,
                              thumbnailSize: ThumbnailSize.square(120),
                            ),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      title: Text(a.title ?? 'Photo'),
                      subtitle: Text(
                        GalleryProvider.formatBytes(g.sizes[a.id] ?? 0),
                      ),
                      onTap: () => pushMoss(
                        context,
                        ViewerScreen(
                          items: biggest,
                          initialIndex: biggest.indexOf(a),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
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
