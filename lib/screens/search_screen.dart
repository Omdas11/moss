import 'profile_screen.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../widgets.dart';
import 'viewer_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final results = _query.isEmpty ? <AssetEntity>[] : gallery.search(_query);
    final selecting = gallery.selected.isNotEmpty;
    final view = gallery.folderView;

    return Scaffold(
      appBar: AppBar(
        leading: selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Clear selection',
                onPressed: gallery.clearSelection,
              )
            : null,
        title: Text(
          selecting ? '${gallery.selected.length} selected' : 'Search',
        ),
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
          const SettingsButton(),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: 'Name, folder, date or tag',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(height: 12),
          if (_query.isEmpty)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Text(
                    'Explore',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final (hint, icon) in [
                        ('Photos', Icons.photo_outlined),
                        ('Videos', Icons.videocam_outlined),
                        ('Screenshots', Icons.screenshot_rounded),
                      ])
                        ActionChip(
                          avatar: Icon(icon, size: 18),
                          label: Text(hint),
                          onPressed: () => _find(hint),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (gallery.assets.isNotEmpty)
                    Text(
                      'Browse by month',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  for (final date
                      in gallery.assets
                          .map(
                            (a) =>
                                (a.createDateTime.year, a.createDateTime.month),
                          )
                          .toSet()
                          .take(12))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_outlined),
                      title: Text(
                        GalleryProvider.formatMonthYear(date.$1, date.$2),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _find(
                        GalleryProvider.formatMonthYear(date.$1, date.$2),
                      ),
                    ),
                ],
              ),
            )
          else if (results.isEmpty)
            const Expanded(
              child: Center(child: Text('No photos match that search.')),
            )
          else
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '${results.length} results',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: _resultsBody(view, results)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _find(String hint) {
    _controller.text = hint;
    setState(() => _query = hint);
  }

  Widget _resultsBody(MossView view, List<AssetEntity> results) {
    final gallery = context.read<GalleryProvider>();
    switch (view) {
      case MossView.list:
        return ListView.builder(
          padding: EdgeInsets.zero,
          itemCount: results.length,
          itemBuilder: (ctx, i) {
            final a = results[i];
            return AssetListRow(
              asset: a,
              selected: gallery.selected.contains(a.id),
              onTap: () => _tap(results, i),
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
          itemCount: results.length,
          itemBuilder: (ctx, i) {
            final a = results[i];
            return AssetThumb(
              asset: a,
              size: 80,
              borderRadius: 0,
              selected: gallery.selected.contains(a.id),
              isFavourite: gallery.isFavourite(a.id),
              onTap: () => _tap(results, i),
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
          itemCount: results.length,
          itemBuilder: (ctx, i) {
            final a = results[i];
            return AssetThumb(
              asset: a,
              size: 100,
              borderRadius: 0,
              selected: gallery.selected.contains(a.id),
              isFavourite: gallery.isFavourite(a.id),
              onTap: () => _tap(results, i),
              onLongPress: () => gallery.toggleSelect(a.id),
            );
          },
        );
    }
  }

  void _tap(List<AssetEntity> results, int i) {
    final gallery = context.read<GalleryProvider>();
    final a = results[i];
    if (gallery.selected.isNotEmpty) {
      gallery.toggleSelect(a.id);
    } else {
      pushMoss(context, ViewerScreen(items: results, initialIndex: i));
    }
  }
}
