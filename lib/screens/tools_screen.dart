import 'dart:async';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../widgets.dart';
import 'collage_screen.dart';
import 'duplicates_screen.dart';
import 'locked_screen.dart';
import 'private_tools.dart';
import 'profile_screen.dart';
import 'trash_screen.dart';
import 'viewer_screen.dart';
import 'workbench.dart';

/// Tools tab (Phase 3): every existing tool as a grouped 2-column card,
/// reachable in 2 taps. Rendering never loads the catalog; statuses use
/// the Phase 1 cached catalog/summary and local counts only. Tools that
/// need input open [ToolPickerScreen] first.
class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = context.watch<GalleryProvider>();
    int noteCount(String key) =>
        g.notes.values.fold(0, (p, n) => p + (n[key]?.length ?? 0));
    final groups = <MapEntry<String, List<_ToolCard>>>[
      _group('Clean up', [
        _ToolCard(
          Icons.copy_all_outlined,
          'Duplicates & similar',
          g.scanDone ? g.scanStatus : 'Find exact and similar copies',
          (c) => pushMoss(c, const DuplicatesScreen()),
        ),
        _ToolCard(
          Icons.auto_awesome_outlined,
          'Best shot',
          'Compare similar photos for sharpness',
          (c) => _pickAndRun(
            c,
            action: 'Compare best shots',
            title: 'Best shot',
            intro:
                'Pick similar photos to compare sharpness. '
                'Originals are not changed.',
            imagesOnly: true,
            min: 2,
          ),
        ),
        _ToolCard(
          Icons.compress,
          'Compress',
          'Save smaller copies of photos',
          (c) => _pickAndRun(
            c,
            action: 'Compress photos',
            title: 'Compress',
            intro:
                'Pick photos to save smaller copies beside the originals. '
                'Originals are not changed.',
            imagesOnly: true,
          ),
        ),
        _ToolCard(
          Icons.data_usage_rounded,
          'Storage',
          g.sizesComplete ? g.storageSummary : 'See what uses space',
          showStorageSheet,
        ),
        _ToolCard(
          Icons.delete_outline_rounded,
          'Trash',
          g.trash.isEmpty
              ? 'Empty'
              : '${g.trash.length} items · '
                    '${GalleryProvider.formatBytes(g.trashBytes)}',
          (c) => pushMoss(c, const TrashScreen()),
        ),
      ]),
      _group('Create', [
        _ToolCard(
          Icons.grid_view_rounded,
          'Collage',
          'Make a 16:9 collage from 2-6 photos',
          (c) async {
            final picked = await _pick(
              c,
              title: 'Collage',
              intro:
                  'Pick 2-6 photos for a collage. '
                  'Originals are not changed.',
              imagesOnly: true,
              min: 2,
              max: 6,
            );
            if (picked != null && c.mounted) {
              await pushMoss(c, CollageScreen(initial: picked));
            }
          },
        ),
        _ToolCard(
          Icons.picture_as_pdf_outlined,
          'Photo book PDF',
          'Export photos as a PDF book',
          (c) => _pickAndRun(
            c,
            action: 'Photo book PDF',
            title: 'Photo book PDF',
            intro:
                'Pick photos to export as a PDF book. '
                'Originals are not changed.',
            imagesOnly: true,
          ),
        ),
        _ToolCard(
          Icons.content_cut,
          'Trim/mute video',
          'Save a trimmed copy of one video',
          (c) => _pickAndRun(
            c,
            action: 'Trim or mute video',
            title: 'Trim/mute video',
            intro:
                'Pick one video to trim or mute. '
                'A copy is saved; the original is not changed.',
            videosOnly: true,
            max: 1,
          ),
        ),
      ]),
      _group('Private', [
        _ToolCard(
          Icons.lock_outline_rounded,
          'Locked folder',
          g.locked.isEmpty ? 'Empty' : '${g.locked.length} locked items',
          (c) => pushMoss(c, const LockedScreen()),
        ),
        _ToolCard(
          Icons.camera_alt_outlined,
          'Private camera',
          'Shots go straight to the locked folder',
          (c) async {
            final go = await showDialog<bool>(
              context: c,
              builder: (d) => AlertDialog(
                title: const Text('Private camera'),
                content: const Text(
                  'Photos you take go straight into the locked folder '
                  'and never reach the gallery.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Open camera'),
                  ),
                ],
              ),
            );
            if (go == true && c.mounted) {
              await task(c, () => runPrivateCamera(c));
            }
          },
        ),
        _ToolCard(
          Icons.visibility_off_outlined,
          'Safe Show',
          'Show photos without leaving the set',
          (c) => _pickAndRun(
            c,
            action: 'Safe Show',
            title: 'Safe Show',
            intro:
                'Pick photos to show one by one; your PIN is needed to '
                'leave. Originals are not changed.',
            imagesOnly: true,
          ),
        ),
        _ToolCard(
          Icons.grid_view_outlined,
          'Guest grid',
          'Hand over a locked grid of photos',
          (c) => _pickAndRun(
            c,
            action: 'Guest grid',
            title: 'Guest grid',
            intro:
                'Pick photos for a guest grid; your PIN is needed to '
                'leave. Originals are not changed.',
            imagesOnly: true,
          ),
        ),
        _ToolCard(
          Icons.ios_share_outlined,
          'Share without metadata',
          'Share clean JPEG copies',
          (c) => _pickAndRun(
            c,
            action: 'Share clean JPEGs',
            title: 'Share without metadata',
            intro:
                'Pick photos to share as clean JPEGs with metadata '
                'removed. Originals are not changed.',
            imagesOnly: true,
          ),
        ),
      ]),
      _group('Organise', [
        _ToolCard(
          Icons.photo_album_outlined,
          'Add to album',
          '${noteCount('album')} album entries',
          (c) => _pickAndRun(
            c,
            action: 'Add to album',
            title: 'Add to album',
            intro:
                'Pick items to add to a Moss album. '
                'Files are not moved or changed.',
          ),
        ),
        _ToolCard(
          Icons.label_outline,
          'Tags',
          '${noteCount('tag')} tags',
          (c) => _pickAndRun(
            c,
            action: 'Add tag',
            title: 'Tags',
            intro:
                'Pick items to tag. '
                'Originals are not changed.',
          ),
        ),
        _ToolCard(
          Icons.menu_book_outlined,
          'Journal',
          '${noteCount('journal')} journal entries',
          (c) => _pickAndRun(
            c,
            action: 'Journal entry',
            title: 'Journal',
            intro:
                'Pick items to write a journal entry for. '
                'Originals are not changed.',
          ),
        ),
        _ToolCard(
          Icons.mic_none_outlined,
          'Voice notes',
          '${noteCount('voice')} voice notes',
          (c) => _pickAndRun(
            c,
            action: 'Voice note',
            title: 'Voice notes',
            intro:
                'Pick items to attach a voice note to. '
                'Originals are not changed.',
          ),
        ),
        _ToolCard(
          Icons.collections_bookmark_outlined,
          'Albums & journal',
          'Browse albums, tags and journal',
          (c) => pushMoss(c, const Notebooks()),
        ),
        _ToolCard(
          Icons.place_outlined,
          'Places',
          'See where photos were taken',
          (c) => _pickAndRun(
            c,
            action: 'Places',
            title: 'Places',
            intro:
                'Pick photos to see their locations on a map. '
                'Originals are not changed.',
            imagesOnly: true,
          ),
        ),
        _ToolCard(
          Icons.document_scanner_outlined,
          'Index text and objects',
          g.indexStatus.isEmpty
              ? 'Make photo text searchable, in batches'
              : g.indexStatus,
          (c) => _pickAndRun(
            c,
            action: 'Index text and objects',
            title: 'Index text and objects',
            intro:
                'Pick photos to index their text and objects for search. '
                'Originals are not changed.',
            imagesOnly: true,
          ),
        ),
      ]),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tools'),
        actions: const [SettingsButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                group.key,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 118,
              ),
              itemCount: group.value.length,
              itemBuilder: (_, i) => group.value[i].build(context),
            ),
          ],
        ],
      ),
    );
  }

  MapEntry<String, List<_ToolCard>> _group(
    String name,
    List<_ToolCard> cards,
  ) => MapEntry(name, cards);

  Future<List<AssetEntity>?> _pick(
    BuildContext context, {
    required String title,
    required String intro,
    bool imagesOnly = false,
    bool videosOnly = false,
    int min = 1,
    int? max,
  }) => pushMoss<List<AssetEntity>>(
    context,
    ToolPickerScreen(
      title: title,
      intro: intro,
      imagesOnly: imagesOnly,
      videosOnly: videosOnly,
      min: min,
      max: max,
    ),
  );

  Future<void> _pickAndRun(
    BuildContext context, {
    required String action,
    required String title,
    required String intro,
    bool imagesOnly = false,
    bool videosOnly = false,
    int min = 1,
    int? max,
  }) async {
    final picked = await _pick(
      context,
      title: title,
      intro: intro,
      imagesOnly: imagesOnly,
      videosOnly: videosOnly,
      min: min,
      max: max,
    );
    if (picked != null && picked.isNotEmpty && context.mounted) {
      await runSelectionTool(context, action, picked);
    }
  }
}

class _ToolCard {
  const _ToolCard(this.icon, this.name, this.status, this.open);

  final IconData icon;
  final String name;
  final String status;
  final FutureOr<void> Function(BuildContext) open;

  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '$name. $status',
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => open(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: scheme.primary),
                const SizedBox(height: 8),
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  status,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Photo picker for Tools-tab tools: intro sentence first, tap to
/// select, "Done (n)" returns the picks. Uses the Phase 1 cached
/// catalog, loading it only when a tool actually needs input.
class ToolPickerScreen extends StatefulWidget {
  const ToolPickerScreen({
    super.key,
    required this.title,
    required this.intro,
    this.imagesOnly = false,
    this.videosOnly = false,
    this.min = 1,
    this.max,
  });

  final String title;
  final String intro;
  final bool imagesOnly;
  final bool videosOnly;
  final int min;
  final int? max;

  @override
  State<ToolPickerScreen> createState() => _ToolPickerScreenState();
}

class _ToolPickerScreenState extends State<ToolPickerScreen> {
  final _picked = <String, AssetEntity>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GalleryProvider>().needCatalog(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.watch<GalleryProvider>();
    final items = g.assets.where((a) {
      if (widget.imagesOnly) return a.type == AssetType.image;
      if (widget.videosOnly) return a.type == AssetType.video;
      return true;
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: _picked.length >= widget.min
                ? () => Navigator.pop(context, _picked.values.toList())
                : null,
            child: Text('Done (${_picked.length})'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Text(widget.intro),
          ),
          if (!g.catalogReady && g.timeline != null)
            const LinearProgressIndicator(),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      g.catalogReady
                          ? 'Nothing to pick here yet.'
                          : 'Loading your library…',
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(2),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 2,
                          crossAxisSpacing: 2,
                        ),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final a = items[i];
                      final picked = _picked.containsKey(a.id);
                      return AssetThumb(
                        asset: a,
                        size: 100,
                        selected: picked,
                        onTap: () => setState(() {
                          if (picked) {
                            _picked.remove(a.id);
                          } else if (widget.max == null ||
                              _picked.length < widget.max!) {
                            _picked[a.id] = a;
                          }
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Storage sheet shared by Albums and the Tools tab.
void showStorageSheet(BuildContext context) {
  final gallery = context.read<GalleryProvider>();
  gallery.ensureSizes();
  showModalBottomSheet<void>(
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
                Text('Storage', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text(
                  'See what uses space, biggest files first. '
                  'Nothing is deleted here.',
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
