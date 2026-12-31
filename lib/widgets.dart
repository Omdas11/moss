import 'screens/workbench.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import 'services/thumbnail.dart';

import 'package:provider/provider.dart';

import 'providers/gallery_provider.dart';
import 'providers/theme_provider.dart';

/// Shared page transition for the whole app: fade + slight slide,
/// 280ms, easeOutCubic. Use [pushMoss] for EVERY Navigator.push.
Future<T?> pushMoss<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => page,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Moss logo — clean geometric mark: soft rounded moss mounds in emerald
/// with a small two-leaf sprout. Drawn with CustomPaint (no image asset
/// needed in-app); the launcher icon is the matching PNG in assets/.
class MossLogo extends StatelessWidget {
  const MossLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _MossLogoPainter());
  }
}

class _MossLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final groundY = h * 0.68;

    Paint fill(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.fill;

    // Back mounds (upper half-ellipses).
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.30, groundY),
        width: w * 0.42,
        height: h * 0.34,
      ),
      math.pi,
      math.pi,
      true,
      fill(const Color(0xFF34D399)),
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.72, groundY),
        width: w * 0.40,
        height: h * 0.30,
      ),
      math.pi,
      math.pi,
      true,
      fill(const Color(0xFF6EE7B7)),
    );
    // Front mound.
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.50, groundY),
        width: w * 0.58,
        height: h * 0.46,
      ),
      math.pi,
      math.pi,
      true,
      fill(const Color(0xFF10B981)),
    );
    // Sprout: two small leaves, tilted apart.
    void leaf(double cx, double cy, double angle, Color color) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * 0.13, height: h * 0.26),
        fill(color),
      );
      canvas.restore();
    }

    leaf(w * 0.40, h * 0.30, -0.55, const Color(0xFFA7F3D0));
    leaf(w * 0.60, h * 0.30, 0.55, const Color(0xFF34D399));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A grid thumbnail. No per-photo share button (removed in v1.1): sharing
/// lives in multi-select and the viewer's overflow menu only.
/// Decoded tiles paint immediately. Selection checkmarks animate.
class AssetThumb extends StatelessWidget {
  const AssetThumb({
    super.key,
    required this.asset,
    required this.size,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.isFavourite = false,
    this.borderRadius = 0,
  });

  final AssetEntity asset;
  final double size;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool isFavourite;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The common timeline cell paints just the image. Avoid a per-tile
    // material, clip, background and overlay stack on a fast fling.
    Widget tile = LayoutBuilder(
      builder: (context, constraints) => Image(
        image: GridThumbnail(
          asset,
          thumbnailBucket(
            constraints.maxWidth * MediaQuery.devicePixelRatioOf(context),
          ),
        ),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        excludeFromSemantics: true,
        frameBuilder: _thumbnailFrame,
        errorBuilder: (_, _, _) => ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image),
        ),
      ),
    );
    if (asset.type == AssetType.video || selected || isFavourite) {
      tile = Stack(
        fit: StackFit.expand,
        children: [
          tile,
          if (asset.type == AssetType.video)
            Positioned(
              right: 4,
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.play_arrow,
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        _duration(asset.duration),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (isFavourite)
            const Positioned(
              left: 4,
              top: 4,
              child: Icon(Icons.favorite, size: 16, color: Colors.red),
            ),
          if (selected)
            Container(
              color: scheme.primary.withValues(alpha: 0.35),
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: CircleAvatar(
                      radius: 12,
                      backgroundColor: scheme.primary,
                      child: const Icon(
                        Icons.check,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Semantics(
      label:
          '${asset.type == AssetType.video ? "Video" : "Photo"}, ${asset.title ?? GalleryProvider.formatDate(asset.createDateTime)}',
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: borderRadius == 0
            ? tile
            : ClipRRect(
                borderRadius: BorderRadius.circular(borderRadius),
                child: tile,
              ),
      ),
    );
  }

  static String _duration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// Soft grey rounded tile shown while the first page of photos loads.
class SkeletonTile extends StatelessWidget {
  const SkeletonTile({super.key, this.borderRadius = 0});

  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(color: scheme.surfaceContainerHighest),
    );
  }
}

/// One row of the list view: thumbnail + title + date + size.
class AssetListRow extends StatelessWidget {
  const AssetListRow({
    super.key,
    required this.asset,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });

  final AssetEntity asset;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = context.select<GalleryProvider, int?>(
      (g) => g.sizes[asset.id],
    );
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 56,
            height: 56,
            child: Image(
              frameBuilder: _thumbnailFrame,
              image: GridThumbnail(
                asset,
                thumbnailBucket(56 * MediaQuery.devicePixelRatioOf(context)),
              ),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: scheme.surfaceContainerHighest,
                child: const Icon(Icons.broken_image),
              ),
            ),
          ),
        ),
        title: Text(
          asset.title ?? 'Photo',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${GalleryProvider.formatDate(asset.createDateTime)}'
          '${size != null ? ' · ${GalleryProvider.formatBytes(size)}' : ''}'
          '${asset.type == AssetType.video ? ' · video' : ''}',
        ),
        trailing: AnimatedScale(
          scale: selected ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: CircleAvatar(
            radius: 12,
            backgroundColor: scheme.primary,
            child: const Icon(Icons.check, size: 16, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Multi-select action bar shared by Photos, folder views and Search.
/// Offers Copy, Move, Delete (to Trash), Favourite, Lock, Share.
/// Copy/Move open a destination picker (existing folders + new folder).
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({super.key});

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Action(
                icon: Icons.ios_share_rounded,
                label: 'Share',
                onTap: () => _shareSelection(context, gallery),
              ),
            ),
            Expanded(
              child: _Action(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                onTap: () => _trashSelection(context, gallery),
              ),
            ),
            Expanded(
              child: _Action(
                icon: Icons.drive_file_move_outlined,
                label: 'Move',
                onTap: () => _copyMove(context, gallery, move: true),
              ),
            ),
            Expanded(
              child: _Action(
                icon: Icons.lock_outline_rounded,
                label: 'Lock',
                onTap: () => _lockSelection(context, gallery),
              ),
            ),
            Expanded(
              child: _Action(
                icon: Icons.more_horiz,
                label: 'More',
                onTap: () => _showMoreSheet(context, gallery),
              ),
            ),
          ],
        ),
      ),
    );
  }


  /// Selection "More" sheet (Phase 3): one level only, grouped
  /// Organise / Create / Private with icons, showing only actions
  /// valid for the current selection. The old More > Tools flat
  /// list is gone.
  void _showMoreSheet(BuildContext context, GalleryProvider gallery) {
    final items = gallery.selectedAssets;
    final tools = selectionTools(items);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final group in ['Organise', 'Create', 'Private']) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    group,
                    style: Theme.of(sheet).textTheme.titleSmall,
                  ),
                ),
                if (group == 'Organise') ...[
                  ListTile(
                    leading: const Icon(Icons.copy),
                    title: const Text('Copy'),
                    onTap: () {
                      Navigator.pop(sheet);
                      _copyMove(context, gallery, move: false);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.favorite_border),
                    title: const Text('Favourite'),
                    onTap: () {
                      Navigator.pop(sheet);
                      _favouriteSelection(context, gallery);
                    },
                  ),
                ],
                for (final tool in tools.where((t) => t.group == group))
                  ListTile(
                    leading: Icon(tool.icon),
                    title: Text(tool.action),
                    onTap: () {
                      Navigator.pop(sheet);
                      runSelectionTool(context, tool.action, items);
                    },
                  ),
              ],
              const Divider(),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Clear selection'),
                onTap: () {
                  Navigator.pop(sheet);
                  gallery.clearSelection();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyMove(
    BuildContext context,
    GalleryProvider gallery, {
    required bool move,
  }) async {
    try {
      await gallery.loadDestinations();
    } on Exception {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to read destination folders.')),
        );
      return;
    }
    if (!context.mounted) return;
    final dest = await showDestinationPicker(context, gallery);
    if (dest == null || !context.mounted) return;
    final items = gallery.selectedAssets;
    final done = move
        ? await gallery.moveAssets(
            items,
            destFolder: dest.$1,
            isNewFolder: dest.$2,
          )
        : await gallery.copyAssets(
            items,
            destFolder: dest.$1,
            isNewFolder: dest.$2,
          );
    gallery.clearSelection();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          done.isEmpty
              ? 'Could not ${move ? 'move' : 'copy'} those files.'
              : '${done.length} ${move ? 'moved' : 'copied'} to ${dest.$1}.',
        ),
      ),
    );
  }

  Future<void> _trashSelection(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    final items = gallery.selectedAssets;
    final moved = await gallery.moveManyToTrash(items);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            moved == 0 ? 'No items moved.' : '$moved moved to trash.',
          ),
        ),
      );
    }
  }

  Future<void> _favouriteSelection(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    for (final a in gallery.selectedAssets) {
      if (!gallery.isFavourite(a.id)) await gallery.toggleFavourite(a.id);
    }
    gallery.clearSelection();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Added to favourites.')));
    }
  }

  Future<void> _lockSelection(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    if (!gallery.hasPin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set a PIN in the Locked folder first.')),
      );
      return;
    }
    final items = gallery.selectedAssets;
    final count = await gallery.lockMany(items);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$count moved to locked folder.')));
    }
  }

  Future<void> _shareSelection(
    BuildContext context,
    GalleryProvider gallery,
  ) async {
    final items = gallery.selectedAssets;
    final ok = await gallery.shareAssets(items);
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share those files.')),
      );
    }
    gallery.clearSelection();
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// Destination picker for Copy / Move: existing folders + a "New folder"
/// text field. Returns (folder name, isNewFolder), or null if cancelled.
Future<(String, bool)?> showDestinationPicker(
  BuildContext context,
  GalleryProvider gallery,
) {
  final controller = TextEditingController();
  final folders = gallery.folderNames;
  return showDialog<(String, bool)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        return AlertDialog(
          title: const Text('Choose destination folder'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'New folder',
                      hintText: 'e.g. Holiday 2026',
                      prefixIcon: Icon(Icons.create_new_folder),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: controller.text.trim().isEmpty
                        ? null
                        : () =>
                              Navigator.of(ctx)
                                  .pop((controller.text.trim(), true)),
                    child: const Text('Create new folder'),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Existing folders',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  for (final f in folders)
                    ListTile(
                      leading: const Icon(Icons.folder),
                      title: Text(f),
                      contentPadding: EdgeInsets.zero,
                      onTap: () => Navigator.of(ctx).pop((f, false)),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    ),
  );
}


/// Home folder visibility picker (Phase 4 addition): Camera only,
/// Selected folders, or All folders for the Photos grid. Folder names
/// and counts come from the cached catalog; opening the sheet asks for
/// the catalog if it is not loaded yet.
Future<void> showHomeFoldersSheet(
  BuildContext context,
  GalleryProvider gallery,
) {
  gallery.needCatalog(true);
  var mode = gallery.homeFolderMode;
  final chosen = {...gallery.selectedHomeFolders};
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) {
        final g = sheet.watch<GalleryProvider>();
        final folders = g.catalogReady ? g.albumsSummary.folders : null;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * .85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Text(
                    'Home folders',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'Choose which folders appear on the Photos home grid. '
                    'Albums, Search and Tools always show everything.',
                  ),
                ),
                for (final m in HomeFolderMode.values)
                  RadioListTile<HomeFolderMode>(
                    value: m,
                    groupValue: mode,
                    title: Text(m.label),
                    subtitle: Text(switch (m) {
                      HomeFolderMode.camera =>
                        'Default, like other gallery apps',
                      HomeFolderMode.selected => 'Pick folders below',
                      HomeFolderMode.all => 'Every folder on this device',
                    }),
                    onChanged: (v) => setState(() => mode = v!),
                  ),
                if (mode == HomeFolderMode.selected)
                  Flexible(
                    child: folders == null
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Text('Loading folders...'),
                              ],
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              for (final f in folders)
                                CheckboxListTile(
                                  value: chosen.contains(f.key),
                                  title: Text(f.key),
                                  subtitle: Text('${f.value} items'),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      chosen.add(f.key);
                                    } else {
                                      chosen.remove(f.key);
                                    }
                                  }),
                                ),
                            ],
                          ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheet),
                        child: const Text('Cancel'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed:
                            mode == HomeFolderMode.selected && chosen.isEmpty
                            ? null
                            : () async {
                                await g.setHomeFolderMode(
                                  mode,
                                  selected: chosen,
                                );
                                if (sheet.mounted) Navigator.pop(sheet);
                              },
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// AppBar button that cycles the theme mode (System, Light, Dark).
/// The theme itself is picked in Profile.
class ThemeModeButton extends StatelessWidget {
  const ThemeModeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    return IconButton(
      icon: Icon(
        themeProvider.mode == MossThemeMode.light
            ? Icons.light_mode
            : themeProvider.mode == MossThemeMode.dark
            ? Icons.dark_mode
            : Icons.brightness_auto,
      ),
      tooltip: 'Theme: ${themeProvider.mode.label}',
      onPressed: () => themeProvider.cycle(),
    );
  }
}

/// Small stat card used on the Albums screen.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.secondaryContainer,
                child: Icon(icon, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _thumbnailFrame(
  BuildContext context,
  Widget child,
  int? frame,
  bool sync,
) {
  if (frame == null)
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
  final gallery = context.read<GalleryProvider>();
  if (gallery.timingThumbnail) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!gallery.timingThumbnail ||
          !context.mounted ||
          !TickerMode.of(context))
        return;
      final box = context.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(
            Offset.zero & MediaQuery.sizeOf(context),
          )) {
        gallery.thumbnailPainted();
      }
    });
  }
  if (sync ||
      MediaQuery.disableAnimationsOf(context) ||
      Scrollable.maybeOf(context)?.position.isScrollingNotifier.value == true)
    return child;
  return TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 100),
    builder: (_, value, child) => Opacity(opacity: value, child: child),
    child: child,
  );
}
