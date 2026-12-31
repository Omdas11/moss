import 'dart:async';

import 'profile_screen.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../services/jobs.dart';
import '../widgets.dart';
import 'viewer_screen.dart';
import 'workbench.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';
  String? _chip;
  List<String> _recent = [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(
          () => _recent = prefs.getStringList('moss_recent_searches') ?? [],
        );
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _remember(String value) async {
    final clean = value.trim();
    if (clean.isEmpty) return;
    _recent = [clean, ..._recent.where((r) => r != clean)].take(8).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('moss_recent_searches', _recent);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    var results = _query.isEmpty
        ? <AssetEntity>[]
        : gallery.search(_query);
    if (_chip != null) {
      final base = _query.isEmpty ? gallery.assets : results;
      final screenshotIds = _chip == 'Screenshots'
          ? gallery.search('screenshots').map((a) => a.id).toSet()
          : const <String>{};
      results = base.where((a) {
        return switch (_chip) {
          'Videos' => a.type == AssetType.video,
          'Screenshots' => screenshotIds.contains(a.id),
          'Favourites' => gallery.isFavourite(a.id),
          _ => true,
        };
      }).toList();
    }
    final searching = _query.isNotEmpty || _chip != null;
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
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 250), () {
                  if (mounted) setState(() => _query = v);
                });
              },
              onSubmitted: _remember,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (label, icon) in [
                  ('Videos', Icons.videocam_outlined),
                  ('Screenshots', Icons.screenshot_rounded),
                  ('Favourites', Icons.favorite_rounded),
                ])
                  FilterChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(label),
                    selected: _chip == label,
                    onSelected: (selected) =>
                        setState(() => _chip = selected ? label : null),
                  ),
              ],
            ),
          ),
          if (gallery.indexing ||
              (gallery.indexJob?.resumable ?? false))
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(
                gallery.indexStatus.isEmpty
                    ? 'Indexing photos'
                    : gallery.indexStatus,
              ),
              subtitle: gallery.indexing
                  ? LinearProgressIndicator(value: gallery.indexProgress)
                  : null,
              trailing: Wrap(
                spacing: 4,
                children: [
                  if (gallery.indexing) ...[
                    TextButton(
                      onPressed: gallery.pauseIndex,
                      child: const Text('Pause'),
                    ),
                    TextButton(
                      onPressed: gallery.stopIndex,
                      child: const Text('Cancel'),
                    ),
                  ] else
                    TextButton(
                      onPressed: () => showJobOptionsSheet(
                        context,
                        type: MossJobType.photoIndex,
                        runBatch: (batchSize) =>
                            gallery.indexPhotos(batchSize: batchSize),
                      ),
                      child: const Text('Resume'),
                    ),
                ],
              ),
            ),
          if (_query.isNotEmpty && !gallery.hasIndexedText)
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Text in photos is not indexed yet'),
              subtitle: const Text(
                'Index photos to search words inside them. Runs on this '
                'phone and can be cancelled.',
              ),
              trailing: TextButton(
                onPressed: () => showJobOptionsSheet(
                  context,
                  type: MossJobType.photoIndex,
                  runBatch: (batchSize) =>
                      gallery.indexPhotos(batchSize: batchSize),
                ),
                child: const Text('Index photos'),
              ),
            ),
          const SizedBox(height: 12),
          if (!searching)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                children: [
                  if (_recent.isNotEmpty) ...[
                    Text(
                      'Recent searches',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final recent in _recent)
                          ActionChip(
                            avatar: const Icon(Icons.history, size: 18),
                            label: Text(recent),
                            onPressed: () => _find(recent),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (gallery.assets.isNotEmpty)
                    Text(
                      'Browse by month',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  for (final year
                      in groupMonthsByYear(
                        gallery.albumsSummary.months,
                      ).entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 20, bottom: 8),
                      child: Text(
                        '${year.key}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.35,
                          ),
                      itemCount: year.value.length,
                      itemBuilder: (_, i) {
                        final date = year.value[i].key;
                        final count = year.value[i].value;
                        return Card(
                          margin: EdgeInsets.zero,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _find(
                              GalleryProvider.formatMonthYear(
                                date.$1,
                                date.$2,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.calendar_month_outlined,
                                    size: 20,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    GalleryProvider.formatMonthYear(
                                      date.$1,
                                      date.$2,
                                    ).split(' ').first,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '$count items',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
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
    _remember(hint);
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
