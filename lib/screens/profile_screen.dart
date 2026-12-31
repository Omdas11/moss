import 'workbench.dart';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../providers/theme_provider.dart';
import '../services/diagnostics.dart';
import '../theme.dart';
import '../widgets.dart';
import 'logs_screen.dart';

/// Profile tab: Moss logo + version, theme picker (6 themes + mode),
/// and a storage breakdown. Fully offline.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.active = true});
  final bool active;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _wasActive = false;
  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final active = widget.active && gallery.hasPermission && !gallery.loading;
    if (active) {
      final entered = !_wasActive;
      if (entered || (!gallery.sizesComplete && !gallery.sizesUnavailable)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !widget.active || gallery.loading) return;
          gallery.ensureSizes();
          if (entered) gallery.refreshFreeSpace();
        });
      }
    }
    _wasActive = active;
    final scheme = Theme.of(context).colorScheme;

    final photos = gallery.assets
        .where((a) => a.type == AssetType.image)
        .length;
    final videos = gallery.assets
        .where((a) => a.type == AssetType.video)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: const [ThemeModeButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text('About', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const MossLogo(size: 64),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Moss',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Version $kMossVersion',
                          style: TextStyle(color: Colors.grey),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Build $kMossBuild  ·  Offline gallery',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.auto_stories),
            title: const Text("Albums, tags & journal"),
            subtitle: const Text("Browse by collection or date"),
            onTap: () => pushMoss(context, const Notebooks()),
          ),
          const SizedBox(height: 16),
          Text('Theme', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: MossStyle.space8,
            runSpacing: MossStyle.space8,
            children: [
              for (final def in MossThemes.all)
                _ThemePreviewCard(
                  def: def,
                  selected: themeProvider.themeId == def.id,
                  onTap: () => themeProvider.setTheme(def.id),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final mode in MossThemeMode.values)
                ChoiceChip(
                  avatar: Icon(switch (mode) {
                    MossThemeMode.system => Icons.brightness_auto_outlined,
                    MossThemeMode.light => Icons.light_mode_outlined,
                    MossThemeMode.dark => Icons.dark_mode_outlined,
                  }, size: 18),
                  label: Text(mode.label),
                  selected: themeProvider.mode == mode,
                  onSelected: (_) => themeProvider.setMode(mode),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pure black'),
            subtitle: const Text('True black background in Dark mode'),
            value: themeProvider.pureBlack,
            onChanged: themeProvider.setPureBlack,
          ),
          const SizedBox(height: 24),
          Text('Storage', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          gallery.storageSummary,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (gallery.sizesUnavailable)
                        IconButton(
                          onPressed: gallery.ensureSizes,
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Retry sizes',
                        ),
                      if (gallery.hasPermission &&
                          !gallery.sizesComplete &&
                          !gallery.sizesUnavailable)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Segmented bar: photos vs videos (a true partition).
                  _SegmentedBar(
                    segments: [
                      (gallery.photosBytes, scheme.primary, 'Photos'),
                      (gallery.videosBytes, scheme.tertiary, 'Videos'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _BreakdownRow(
                    label: 'Photos',
                    bytes: gallery.photosBytes,
                    total: gallery.totalKnownBytes,
                    color: scheme.primary,
                  ),
                  _BreakdownRow(
                    label: 'Videos',
                    bytes: gallery.videosBytes,
                    total: gallery.totalKnownBytes,
                    color: scheme.tertiary,
                  ),
                  _BreakdownRow(
                    label: 'Screenshots (included in Photos)',
                    bytes: gallery.screenshotsBytes,
                    total: gallery.totalKnownBytes,
                    color: scheme.secondary,
                  ),
                  _BreakdownRow(
                    label: 'Downloads (included in Photos)',
                    bytes: gallery.downloadsBytes,
                    total: gallery.totalKnownBytes,
                    color: scheme.secondary,
                  ),
                  const Divider(height: 24),
                  const Text(
                    'Biggest folders',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (gallery.biggestFolders.isEmpty)
                    const Text(
                      'Sizes still scanning — check back in a moment.',
                      style: TextStyle(color: Colors.grey),
                    )
                  else
                    for (final f in gallery.biggestFolders)
                      _BreakdownRow(
                        label: f.$1,
                        bytes: f.$2,
                        total: gallery.totalKnownBytes,
                        color: scheme.primary,
                      ),
                  const Divider(height: 24),
                  _InfoRow(
                    label: 'Duplicate waste',
                    value: gallery.scanDone
                        ? GalleryProvider.formatBytes(
                            gallery.duplicateWasteBytes,
                          )
                        : 'Run the Duplicates scan to see this',
                  ),
                  _InfoRow(
                    label: 'Trash',
                    value:
                        '${GalleryProvider.formatBytes(gallery.trashBytes)} '
                        '(${gallery.trash.length} items, 30 days)',
                  ),
                  if (gallery.freeSpaceChecked &&
                      gallery.freeSpaceBytes != null)
                    _InfoRow(
                      label: 'Free space on device',
                      value: GalleryProvider.formatBytes(
                        gallery.freeSpaceBytes!,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Library', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                _InfoRow(label: 'Photos', value: '$photos'),
                _InfoRow(label: 'Videos', value: '$videos'),
                _InfoRow(
                  label: 'Favourites',
                  value: '${gallery.favourites.length}',
                ),
                _InfoRow(
                  label: 'Locked items',
                  value: '${gallery.locked.length}',
                ),
                _InfoRow(
                  label: 'Trash items',
                  value: '${gallery.trash.length}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Diagnostics: the persistent log — view, copy, share, clear.
          Card(
            child: ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Diagnostics & logs'),
              subtitle: const Text('App log — helpful when reporting a bug'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pushMoss(context, const LogsScreen()),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Moss is fully offline — no account, no cloud, no uploads.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// Theme preview card: a mini photo grid in the theme's own colours.
class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.def,
    required this.selected,
    required this.onTap,
  });

  final MossThemeDef def;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final bg = def.background(brightness);
    final accent = def.accent(brightness);
    final scheme = Theme.of(context).colorScheme;
    // Mini grid tiles: accent shades over the theme background.
    final tiles = [
      accent,
      Color.alphaBlend(accent.withValues(alpha: .55), bg),
      Color.alphaBlend(accent.withValues(alpha: .30), bg),
      Color.alphaBlend(accent.withValues(alpha: .75), bg),
      Color.alphaBlend(accent.withValues(alpha: .40), bg),
      accent,
      Color.alphaBlend(accent.withValues(alpha: .30), bg),
      accent,
      Color.alphaBlend(accent.withValues(alpha: .60), bg),
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: '${def.name} theme',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MossStyle.radiusCard),
        child: Container(
          width: 104,
          padding: const EdgeInsets.all(MossStyle.space8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(MossStyle.radiusCard),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(MossStyle.radiusGrid),
                child: GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final tile in tiles) ColoredBox(color: tile),
                  ],
                ),
              ),
              const SizedBox(height: MossStyle.space8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      def.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: brightness == Brightness.dark
                            ? const Color(0xFFF2F4F2)
                            : const Color(0xFF161A17),
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle, size: 18, color: accent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segmented bar: one segment per (bytes, colour); widths by share.
class _SegmentedBar extends StatelessWidget {
  const _SegmentedBar({required this.segments});

  final List<(int, Color, String)> segments;

  @override
  Widget build(BuildContext context) {
    final total = segments.fold<int>(0, (p, e) => p + e.$1);
    final scheme = Theme.of(context).colorScheme;
    if (total <= 0) {
      return Container(
        height: 12,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Row(
        children: [
          for (final s in segments)
            if (s.$1 > 0)
              Expanded(
                flex: s.$1,
                child: Container(height: 12, color: s.$2),
              ),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.bytes,
    required this.total,
    required this.color,
  });

  final String label;
  final int bytes;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? (bytes / total * 100) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(label)),
                    Text(
                      GalleryProvider.formatBytes(bytes),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: total > 0 ? bytes / total : 0,
                    minHeight: 6,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    color: color,
                  ),
                ),
                Text(
                  '${pct.toStringAsFixed(1)}%',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.fromPhotos = false});
  final bool fromPhotos;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Settings',
    icon: const Icon(Icons.settings_outlined),
    onPressed: () async {
      final g = context.read<GalleryProvider>();
      if (fromPhotos) g.needCatalog(true);
      try {
        await pushMoss(context, const ProfileScreen());
      } finally {
        if (fromPhotos && context.mounted) g.needCatalog(false);
      }
    },
  );
}
