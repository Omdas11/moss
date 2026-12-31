import 'package:flutter/services.dart';

import 'atlas.dart';
import '../services/quality.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/gallery_provider.dart';
import '../services/jobs.dart';
import '../widgets.dart';
import '../services/vault.dart';
import 'private_tools.dart';
import 'viewer_screen.dart';

Uint8List cleanPhoto((String, int) source) {
  final image = img.bakeOrientation(
    img.decodeImage(File(source.$1).readAsBytesSync())!,
  );
  final rgb = img.Image(width: image.width, height: image.height);
  img.compositeImage(rgb, image);
  return img.encodeJpg(rgb, quality: source.$2);
}

/// One selection tool action: label, icon and the group it belongs to
/// in the selection "More" sheet (Phase 3).
class SelectionTool {
  const SelectionTool(this.action, this.icon, this.group);
  final String action;
  final IconData icon;
  final String group;
}

/// Actions valid for [items], grouped Organise / Create / Private.
/// Photo-only actions hide when no photo is selected; trim only shows
/// for a single video.
List<SelectionTool> selectionTools(List<AssetEntity> items) {
  final photos = items.where((a) => a.type == AssetType.image).toList();
  return [
    const SelectionTool('Add to album', Icons.photo_album_outlined, 'Organise'),
    const SelectionTool('Add tag', Icons.label_outline, 'Organise'),
    const SelectionTool('Journal entry', Icons.menu_book_outlined, 'Organise'),
    const SelectionTool('Voice note', Icons.mic_none_outlined, 'Organise'),
    if (photos.isNotEmpty) ...[
      const SelectionTool('Places', Icons.place_outlined, 'Organise'),
      const SelectionTool(
        'Index text and objects',
        Icons.document_scanner_outlined,
        'Organise',
      ),
      const SelectionTool('Compress photos', Icons.compress, 'Create'),
      const SelectionTool('Photo book PDF', Icons.picture_as_pdf_outlined, 'Create'),
      const SelectionTool('Compare best shots', Icons.auto_awesome_outlined, 'Create'),
      const SelectionTool('Safe Show', Icons.visibility_off_outlined, 'Private'),
      const SelectionTool('Guest grid', Icons.grid_view_outlined, 'Private'),
      const SelectionTool(
        'Share clean JPEGs',
        Icons.ios_share_outlined,
        'Private',
      ),
    ],
    if (items.length == 1 && items.first.type == AssetType.video)
      const SelectionTool('Trim or mute video', Icons.content_cut, 'Create'),
  ];
}

/// Runs one selection tool on [items]. Shared by the selection "More"
/// sheet and the Tools tab picker (Phase 3). Long per-photo jobs show
/// progress with a working Cancel between photos.
Future<void> runSelectionTool(
  BuildContext context,
  String action,
  List<AssetEntity> items,
) async {
  final g = context.read<GalleryProvider>();
  final photos = items.where((a) => a.type == AssetType.image).toList();
  if (action == 'Index text and objects') {
    // Batch job with pause/resume/schedule instead of running the
    // whole selection at once (2.4.1).
    await showJobOptionsSheet(
      context,
      type: MossJobType.photoIndex,
      runBatch: (batchSize) => g.indexPhotos(
        batchSize: batchSize,
        onlyIds: photos.map((a) => a.id).toList(),
      ),
    );
    return;
  }
  await task(context, () async {
    if (action == 'Voice note') {
      const voice = MethodChannel('moss.voice');
      if (await voice.invokeMethod<bool>('permission') != true ||
          !context.mounted) {
        return;
      }
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      var save = false;
      try {
        await voice.invokeMethod('record', id);
        if (context.mounted) {
          save =
              await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Recording voice note'),
                  content: const Text(
                    'Audio stays on this phone outside the vault. Stop before switching apps.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Discard'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Stop and save'),
                    ),
                  ],
                ),
              ) ??
              false;
        }
      } finally {
        await voice.invokeMethod(save ? 'stop' : 'remove', id);
      }
      if (save) await g.annotate(items, 'voice', id);
      return;
    }
    if (action == 'Safe Show' || action == 'Guest grid') {
      if (!g.hasPin) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Set a PIN in Locked folder first.')),
        );
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Guest(photos, action == 'Guest grid'),
        ),
      );
      return;
    }
    if (action == 'Places') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => Atlas(photos)),
      );
      return;
    }
    if (action == 'Compare best shots') {
      final scores = <(AssetEntity, double, int)>[];
      final progress = _JobProgress(context, 'Comparing best shots', photos.length);
      for (final a in photos) {
        if (progress.cancelled) break;
        progress.advance();
        final data = await a.thumbnailDataWithSize(
          const ThumbnailSize(512, 512),
        );
        if (data == null) continue;
        final s = await compute(quality, data);
        scores.add((a, s.$1, s.$2));
      }
      progress.finish();
      scores.sort((a, b) => b.$2.compareTo(a.$2));
      if (!context.mounted || scores.isEmpty) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => ListView.builder(
          itemCount: scores.length,
          itemBuilder: (_, i) {
            final s = scores[i];
            return ListTile(
              leading: Image(
                image: AssetEntityImageProvider(s.$1, isOriginal: false),
              ),
              title: Text(
                i == 0
                    ? 'Sharpest candidate'
                    : distance(scores.first.$3, s.$3) <= 8
                    ? 'Similar to first'
                    : 'Photo ${i + 1}',
              ),
              subtitle: Text(
                'Edge contrast ${s.$2.round()} · higher suggests sharper',
              ),
              onTap: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => ViewerScreen(
                    items: scores.map((s) => s.$1).toList(),
                    initialIndex: i,
                  ),
                ),
              ),
            );
          },
        ),
      );
      return;
    }
    if (action == 'Trim or mute video') {
      final a = items.first;
      final start = int.tryParse(
        await input(context, 'Start in seconds (0–${a.duration})') ?? '',
      );
      if (start == null || !context.mounted) return;
      final end = int.tryParse(
        await input(context, 'End in seconds (up to ${a.duration})') ?? '',
      );
      if (end == null || !context.mounted) return;
      if (start < 0 || end <= start || end > a.duration) {
        throw const FormatException();
      }
      final mute = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Save trimmed copy?'),
          actions: [
            for (final flag in [true, false])
              TextButton(
                onPressed: () => Navigator.pop(c, flag),
                child: Text(flag ? 'Mute' : 'Keep audio'),
              ),
          ],
        ),
      );
      if (mute == null) return;
      final out = File(
        '${(await getTemporaryDirectory()).path}/clip_${DateTime.now().microsecondsSinceEpoch}.mp4',
      );
      try {
        await Vault.channel.invokeMethod('clip', {
          'path': (await a.loadFile())!.path,
          'out': out.path,
          'start': start,
          'end': end,
          'mute': mute,
        });
        await PhotoManager.editor.saveVideo(
          out,
          title: out.uri.pathSegments.last,
        );
      } finally {
        if (await out.exists()) await out.delete();
      }
      await g.loadLibrary();
      return;
    }
    if (['Add to album', 'Add tag', 'Journal entry'].contains(action)) {
      final value = await input(
        context,
        action == 'Add to album' ? 'Album name · use / for subalbums' : action,
      );
      if (value == null || value.isEmpty) return;
      await g.annotate(
        items,
        action == 'Add to album'
            ? 'album'
            : action == 'Add tag'
            ? 'tag'
            : 'journal',
        value,
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final files = <XFile>[];
    final book = pdf.Document();
    final dir = await (await getTemporaryDirectory()).createTemp('moss-export');
    var i = 0;
    final progress = _JobProgress(context, action, photos.length);
    for (final a in photos) {
      if (progress.cancelled) break;
      progress.advance();
      final f = await a.loadFile();
      if (f == null) continue;
      i++;
      if (action == 'Index text and objects') {
        final text = await Vault.channel.invokeMethod<String>('index', {
          'path': f.path,
        });
        await g.annotate([a], 'index', text ?? '');
      } else if (action == 'Photo book PDF') {
        final bytes = await a.thumbnailDataWithSize(
          const ThumbnailSize(1600, 1600),
        );
        if (bytes == null) continue;
        final image = pdf.MemoryImage(bytes);
        final caption = g.notes[a.id]?['journal']?.join(' · ') ?? '';
        book.addPage(
          pdf.Page(
            build: (_) => pdf.Column(
              children: [
                pdf.Expanded(
                  child: pdf.Center(
                    child: pdf.Image(image, fit: pdf.BoxFit.contain),
                  ),
                ),
                pdf.Text(caption),
              ],
            ),
          ),
        );
      } else {
        final compress = action == 'Compress photos';
        final bytes = await compute(cleanPhoto, (f.path, compress ? 68 : 94));
        if (compress) {
          if (bytes.length < await f.length()) {
            await PhotoManager.editor.saveImage(
              bytes,
              filename: 'Moss_${DateTime.now().microsecondsSinceEpoch}.jpg',
            );
          }
        } else {
          final copy = await File('${dir.path}/Photo_$i.jpg')
              .writeAsBytes(bytes);
          files.add(XFile(copy.path));
        }
      }
    }
    progress.finish();
    if (action == 'Photo book PDF' && i > 0) {
      final file = await File('${dir.path}/Moss.pdf')
          .writeAsBytes(await book.save());
      files.add(XFile(file.path));
    }
    if (files.isNotEmpty) {
      await SharePlus.instance.share(ShareParams(files: files));
    }
    if (action == 'Compress photos') await g.loadLibrary();
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('Processed $i photos')));
    }
  });
}


/// Progress dialog with Cancel for long per-photo jobs. Cancel takes
/// effect between photos; work already done (saved copies, index
/// entries) is kept, and the caller reports how many were processed.
class _JobProgress {
  _JobProgress(BuildContext context, this.title, this.total) {
    if (total > 1 && context.mounted) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) {
          _dialog = c;
          return AlertDialog(
            title: Text(title),
            content: ValueListenableBuilder<int>(
              valueListenable: _done,
              builder: (_, done, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: total == 0 ? null : done / total,
                  ),
                  const SizedBox(height: 8),
                  Text('$done of $total photos'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  cancelled = true;
                  finish();
                },
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      );
    }
  }

  final String title;
  final int total;
  final _done = ValueNotifier<int>(0);
  BuildContext? _dialog;
  bool cancelled = false;
  bool _closed = false;

  void advance() => _done.value++;

  void finish() {
    if (_closed) return;
    _closed = true;
    final dialog = _dialog;
    if (dialog != null && dialog.mounted) Navigator.pop(dialog);
  }
}

class Guest extends StatefulWidget {
  final List<AssetEntity> items;
  final bool grid;
  const Guest(this.items, this.grid, {super.key});
  @override
  State<Guest> createState() => _GuestState();
}

class _GuestState extends State<Guest> {
  late bool grid = widget.grid;
  int index = 0;
  @override
  void initState() {
    super.initState();
    Vault.shield(true);
  }

  @override
  void dispose() {
    Vault.shield(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(grid ? 'Guest photos' : 'Safe Show'),
        actions: [
          if (widget.grid && !grid)
            IconButton(
              onPressed: () => setState(() => grid = true),
              icon: const Icon(Icons.grid_view),
            ),
          IconButton(
            icon: const Icon(Icons.lock_open),
            onPressed: () async {
              final pin = await input(
                context,
                'Enter Moss PIN to leave',
                secret: true,
              );
              if (context.mounted &&
                  pin != null &&
                  context.read<GalleryProvider>().verifyPin(pin)) {
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: grid
          ? GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
              ),
              itemCount: widget.items.length,
              itemBuilder: (_, i) => InkWell(
                onTap: () => setState(() {
                  index = i;
                  grid = false;
                }),
                child: Image(
                  image: AssetEntityImageProvider(
                    widget.items[i],
                    isOriginal: false,
                  ),
                  fit: BoxFit.cover,
                ),
              ),
            )
          : _Slides(widget.items, index),
    ),
  );
}

class _Slides extends StatefulWidget {
  final List<AssetEntity> items;
  final int index;
  const _Slides(this.items, this.index);
  @override
  State<_Slides> createState() => _SlidesState();
}

class _SlidesState extends State<_Slides> {
  late final controller = PageController(initialPage: widget.index);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: controller,
    itemCount: widget.items.length,
    itemBuilder: (_, i) => InteractiveViewer(
      child: Image(image: AssetEntityImageProvider(widget.items[i])),
    ),
  );
}

class Notebooks extends StatelessWidget {
  const Notebooks({super.key});
  @override
  Widget build(BuildContext context) {
    final g = context.watch<GalleryProvider>();
    final groups = <String, Set<AssetEntity>>{};
    for (final a in g.assets) {
      final notes = g.notes[a.id];
      for (final key in ['album', 'tag', 'journal', 'voice']) {
        for (final value in notes?[key] ?? <String>[]) {
          final parts = key == 'album' ? value.split('/') : [value];
          for (var i = 1; i <= parts.length; i++) {
            groups
                .putIfAbsent('$key · ${parts.take(i).join('/')}', () => {})
                .add(a);
          }
        }
      }
    }
    void show(List<AssetEntity> list) {
      if (list.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ViewerScreen(items: list, initialIndex: 0),
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Albums & journal')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.calendar_month),
            title: const Text('Time machine'),
            subtitle: const Text('Jump to a day'),
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                firstDate: DateTime(1900),
                lastDate: DateTime.now(),
                selectableDayPredicate: (d) => g.assets.any(
                  (a) => DateUtils.isSameDay(a.createDateTime, d),
                ),
              );
              if (context.mounted && date != null) {
                show(
                  g.assets
                      .where((a) => DateUtils.isSameDay(a.createDateTime, date))
                      .toList(),
                );
              }
            },
          ),
          if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Select photos, then choose Tools to create an album, tag or journal entry.',
              ),
            ),
          for (final e in groups.entries)
            ListTile(
              leading: e.key.startsWith('voice · ')
                  ? IconButton(
                      icon: const Icon(Icons.play_circle),
                      onPressed: () => task(context, () async {
                        const voice = MethodChannel('moss.voice');
                        await voice.invokeMethod(
                          'play',
                          e.key.split(' · ').last,
                        );
                        if (context.mounted) {
                          await showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Voice note'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('Stop'),
                                ),
                              ],
                            ),
                          );
                        }
                        await voice.invokeMethod('stop');
                      }),
                    )
                  : null,
              title: Text(e.key.startsWith('voice · ') ? 'Voice note' : e.key),
              trailing: Text('${e.value.length}'),
              onTap: () => show(e.value.toList()),
            ),
        ],
      ),
    );
  }
}
