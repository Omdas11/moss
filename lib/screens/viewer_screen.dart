import '../services/thumbnail.dart';
import '../providers/timeline.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../providers/gallery_provider.dart';
import '../theme.dart';
import '../widgets.dart';
import 'edit_screen.dart';
import 'workbench.dart';

class ViewerScreen extends StatefulWidget {
  const ViewerScreen({
    super.key,
    required this.items,
    required this.initialIndex,
    this.title,
    this.timeline,
    this.slideshow = false,
  });

  final List<AssetEntity> items;
  final int initialIndex;
  final String? title;
  final Timeline? timeline;
  final bool slideshow;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late final PageController _controller;
  late int _index;
  Timer? _slideshowTimer;
  bool _playingSlideshow = false;
  bool _bars = true;
  Offset? _start;
  final _pointers = <int>{};
  bool _zoomed = false;
  Widget _photo(AssetEntity a) {
    final image = _ZoomableImage(
      asset: a,
      onZoom: (zoomed) => _zoomed = zoomed,
    );
    return widget.timeline == null
        ? image
        : Hero(tag: 'moss-grid-${a.id}', child: image);
  }

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
    if (widget.slideshow) _startSlideshow();
    _preload();
  }

  void _preload() {
    final page = _index;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final i in [page - 1, page + 1]) {
        if (!mounted || page != _index) return;
        if (i < 0 || i >= (widget.timeline?.count ?? widget.items.length))
          continue;
        try {
          final a = widget.timeline == null
              ? widget.items[i]
              : (await widget.timeline!.page(i))[i % pageLength];
          if (!mounted || page != _index) return;
          if (a.type == AssetType.image)
            unawaited(
              precacheImage(_preview(context, a), context, onError: (_, _) {}),
            );
        } catch (_) {
          /* A neighbour may have disappeared. */
        }
      }
    });
  }

  @override
  void dispose() {
    _slideshowTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _startSlideshow() {
    _playingSlideshow = true;
    _slideshowTimer?.cancel();
    _slideshowTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      final total = widget.timeline?.count ?? widget.items.length;
      if (!mounted || total == 0) return;
      final next = (_index + 1) % total;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
    setState(() {});
  }

  void _stopSlideshow() {
    _playingSlideshow = false;
    _slideshowTimer?.cancel();
    setState(() {});
  }

  bool _awaitingPage = false;
  AssetEntity? _paged;
  AssetEntity get _current => widget.timeline == null
      ? widget.items[_index]
      : _paged ?? widget.items.first;
  Future<void> _changed(int i) async {
    _index = i;
    _zoomed = false;
    _preload();
    if (widget.timeline == null || i == widget.initialIndex) {
      setState(() {
        _paged = null;
        _awaitingPage = false;
      });
      return;
    }
    setState(() => _awaitingPage = true);
    try {
      final page = await widget.timeline!.page(i);
      if (mounted && _index == i && page.isNotEmpty)
        setState(() {
          _paged = page[i % pageLength];
          _awaitingPage = false;
        });
    } catch (_) {
      if (mounted && _index == i) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final asset = _current;
    final isFav = gallery.isFavourite(asset.id);

    return Scaffold(
      // Viewer is always black, whatever the theme or mode.
      backgroundColor: MossStyle.viewerBackground,
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: !_bars
          ? null
          : AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text(
                widget.title ??
                    '${GalleryProvider.formatDate(asset.createDateTime)} '
                        '${asset.createDateTime.hour.toString().padLeft(2, '0')}:'
                        '${asset.createDateTime.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(color: Colors.white),
              ),
              actions: _awaitingPage
                  ? []
                  : [
                      if (widget.slideshow)
                        IconButton(
                          icon: Icon(
                            _playingSlideshow ? Icons.pause : Icons.play_arrow,
                          ),
                          color: Colors.white,
                          tooltip: _playingSlideshow
                              ? 'Pause slideshow'
                              : 'Play slideshow',
                          onPressed: () {
                            if (_playingSlideshow) {
                              _stopSlideshow();
                            } else {
                              _startSlideshow();
                            }
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.info_outline),
                        color: Colors.white,
                        tooltip: 'Details',
                        onPressed: () => _showInfo(context, gallery, asset),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        tooltip: 'More',
                        onSelected: (value) =>
                            _overflow(context, gallery, asset, value),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'move',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.drive_file_move_outline),
                              title: Text('Move'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'copy',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.copy),
                              title: Text('Copy'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'lock',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.lock_outline),
                              title: Text('Lock'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'album',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.photo_album_outlined),
                              title: Text('Add to album'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'slideshow',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.slideshow_outlined),
                              title: Text('Slideshow'),
                            ),
                          ),
                        ],
                      ),
                    ],
            ),
      body: Listener(
        onPointerDown: (e) {
          _pointers.add(e.pointer);
          _start = _pointers.length == 1 && !_zoomed ? e.position : null;
        },
        onPointerCancel: (e) {
          _pointers.remove(e.pointer);
          _start = null;
        },
        onPointerUp: (e) {
          _pointers.remove(e.pointer);
          final start = _start;
          _start = null;
          if (start == null || _zoomed || _awaitingPage) return;
          final delta = e.position - start;
          if (delta.dy.abs() < 85 || delta.dy.abs() < 1.6 * delta.dx.abs())
            return;
          if (delta.dy > 0) {
            Navigator.maybePop(context);
          } else {
            _showInfo(context, gallery, asset);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _bars = !_bars),
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.timeline?.count ?? widget.items.length,
            onPageChanged: _changed,
            itemBuilder: (context, i) {
              if (widget.timeline != null && i == widget.initialIndex) {
                final a = widget.items.first;
                return a.type == AssetType.video
                    ? _VideoPage(asset: a, bars: _bars)
                    : _photo(a);
              }
              if (widget.timeline != null) {
                return FutureBuilder<List<AssetEntity>>(
                  future: widget.timeline!.page(i),
                  builder: (_, snapshot) {
                    if (snapshot.hasError)
                      return const Center(child: Text('Unable to load media'));
                    if (!snapshot.hasData || snapshot.data!.isEmpty)
                      return const Center(child: CircularProgressIndicator());
                    final item = snapshot.data![i % pageLength];
                    return item.type == AssetType.video
                        ? _VideoPage(asset: item, bars: _bars)
                        : _photo(item);
                  },
                );
              }
              final item = widget.items[i];
              if (item.type == AssetType.video) {
                return _VideoPage(asset: item, bars: _bars);
              }
              return _photo(item);
            },
          ),
        ),
      ),
      bottomNavigationBar: !_bars || _awaitingPage
          ? null
          : Container(
              color: Colors.black54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SafeArea(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ViewerAction(
                      icon: Icons.ios_share_rounded,
                      label: 'Share',
                      onTap: () => gallery.quickShare(asset),
                    ),
                    if (asset.type == AssetType.image)
                      _ViewerAction(
                        icon: Icons.edit,
                        label: 'Edit',
                        onTap: () async {
                          final saved = await pushMoss<bool>(
                            context,
                            EditScreen(asset: asset),
                          );
                          if (saved == true && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Edited copy saved to gallery.'),
                              ),
                            );
                          }
                        },
                      ),
                    _ViewerAction(
                      icon: isFav
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: 'Favourite',
                      onTap: () => gallery.toggleFavourite(asset.id),
                    ),
                    _ViewerAction(
                      icon: Icons.delete,
                      label: 'Delete',
                      onTap: () async {
                        final ok = await gallery.moveToTrash(asset);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok ? 'Moved to trash.' : 'Could not delete.',
                            ),
                          ),
                        );
                        if (ok) Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }


  Future<void> _overflow(
    BuildContext context,
    GalleryProvider gallery,
    AssetEntity asset,
    String value,
  ) async {
    switch (value) {
      case 'slideshow':
        if (_playingSlideshow) {
          _stopSlideshow();
        } else {
          _startSlideshow();
        }
      case 'album':
        await runSelectionTool(context, 'Add to album', [asset]);
      case 'lock':
        if (!gallery.hasPin) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Set a PIN in the Locked folder first.'),
            ),
          );
          return;
        }
        final ok = await gallery.lockAsset(asset);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ok ? 'Moved to locked folder.' : 'Could not lock.'),
          ),
        );
        if (ok) Navigator.of(context).pop();
      case 'move':
      case 'copy':
        final move = value == 'move';
        try {
          await gallery.loadDestinations();
        } on Exception {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Unable to read destination folders.'),
              ),
            );
          }
          return;
        }
        if (!context.mounted) return;
        final dest = await showDestinationPicker(context, gallery);
        if (dest == null || !context.mounted) return;
        final done = move
            ? await gallery.moveAssets(
                [asset],
                destFolder: dest.$1,
                isNewFolder: dest.$2,
              )
            : await gallery.copyAssets(
                [asset],
                destFolder: dest.$1,
                isNewFolder: dest.$2,
              );
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              done.isEmpty
                  ? 'Could not ${move ? 'move' : 'copy'} this file.'
                  : '${move ? 'Moved' : 'Copied'} to ${dest.$1}.',
            ),
          ),
        );
        if (move && done.isNotEmpty) Navigator.of(context).pop();
    }
  }

  Future<void> _showInfo(
    BuildContext context,
    GalleryProvider gallery,
    AssetEntity asset,
  ) async {
    var size = gallery.sizes[asset.id];
    File? file;
    String path = '';
    try {
      file = await asset.loadFile();
      path = file?.path ?? '';
      size ??= file == null ? null : await file.length();
    } catch (_) {}
    if (!context.mounted) return;
    final d = asset.createDateTime;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                asset.title ?? 'Photo',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _infoRow('Date', GalleryProvider.formatDate(d)),
              _infoRow(
                'Time',
                '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
              ),
              _infoRow(
                'Type',
                asset.type == AssetType.video ? 'Video' : 'Photo',
              ),
              _infoRow('Resolution', '${asset.width} × ${asset.height}'),
              if (size != null)
                _infoRow('Size', GalleryProvider.formatBytes(size)),
              if (asset.type == AssetType.video)
                _infoRow('Duration', '${asset.duration} sec'),
              if (path.isNotEmpty) _infoRow('Path', path),
              _infoRow('Folder', gallery.folderOf(asset)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: const TextStyle(color: Colors.grey)),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}

/// Full-screen photo with pinch zoom + double-tap zoom.
/// Double-tap cycles 1x -> 2x -> 4x -> 1x, animated over ~250ms
/// (easeOutCubic), zooming into the tapped point.
ImageProvider _preview(BuildContext context, AssetEntity a) {
  final size = MediaQuery.sizeOf(context);
  final ratio = MediaQuery.devicePixelRatioOf(context);
  return AssetEntityImageProvider(
    a,
    isOriginal: false,
    thumbnailSize: ThumbnailSize(
      (size.width * ratio).ceil(),
      (size.height * ratio).ceil(),
    ),
  );
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({required this.asset, required this.onZoom});
  final ValueChanged<bool> onZoom;

  final AssetEntity asset;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  final _controller = TransformationController();
  late final AnimationController _animController;
  Animation<Matrix4>? _animation;
  bool _original = false;
  void _scaleChanged() {
    widget.onZoom(_controller.value.getMaxScaleOnAxis() > 1.01);
    if (!_original && _controller.value.getMaxScaleOnAxis() > 1.02)
      setState(() => _original = true);
  }

  Offset _doubleTapPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_scaleChanged);
    _animController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 250),
        )..addListener(() {
          if (_animation != null) {
            _controller.value = _animation!.value;
          }
        });
  }

  @override
  void dispose() {
    _animController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onDoubleTap() {
    final currentScale = _controller.value.getMaxScaleOnAxis();
    final targetScale = currentScale < 1.5
        ? 2.0
        : currentScale < 3.0
        ? 4.0
        : 1.0;
    final target = targetScale == 1.0 ? Matrix4.identity() : Matrix4.identity()
      ..translateByDouble(
        _doubleTapPosition.dx,
        _doubleTapPosition.dy,
        0.0,
        1.0,
      )
      ..scaleByDouble(targetScale, targetScale, targetScale, 1.0)
      ..translateByDouble(
        -_doubleTapPosition.dx,
        -_doubleTapPosition.dy,
        0.0,
        1.0,
      );
    _animation = Matrix4Tween(begin: _controller.value, end: target).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (details) {
        _doubleTapPosition = details.localPosition;
      },
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 4,
        child: SizedBox.expand(
          child: Image(
            image: _original
                ? AssetEntityImageProvider(widget.asset, isOriginal: true)
                : _preview(context, widget.asset),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, sync) {
              if (frame != null) return child;
              for (final n in [512, 320, 160]) {
                final key = GridThumbnail(widget.asset, n);
                if (imageCache.containsKey(key))
                  return Image(
                    image: key,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  );
              }
              return const Center(child: CircularProgressIndicator());
            },
            errorBuilder: (_, _, _) =>
                const Icon(Icons.broken_image, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({required this.asset, required this.bars});
  final bool bars;

  final AssetEntity asset;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final file = await widget.asset.loadFile();
      if (file == null || !mounted) {
        setState(() => _failed = true);
        return;
      }
      final c = VideoPlayerController.file(file);
      await c.initialize();
      if (!mounted) return;
      setState(() => _controller = c);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Center(
        child: Icon(Icons.broken_image, color: Colors.white, size: 48),
      );
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return GestureDetector(
      onDoubleTap: () {
        setState(() {
          if (c.value.isPlaying) {
            c.pause();
          } else {
            c.play();
          }
        });
      },
      child: Center(
        child: AspectRatio(
          aspectRatio: c.value.aspectRatio,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(c),
              if (widget.bars || !c.value.isPlaying)
                IconButton.filledTonal(
                  tooltip: c.value.isPlaying ? 'Pause video' : 'Play video',
                  onPressed: () async {
                    if (c.value.isPlaying) {
                      await c.pause();
                    } else {
                      await c.play();
                    }
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    c.value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
