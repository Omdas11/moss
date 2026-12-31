import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../providers/theme_provider.dart';
import '../services/diagnostics.dart';
import '../theme.dart';
import '../widgets.dart';
import 'locked_screen.dart';
import 'logs_screen.dart';

/// Settings (Phase 4 order): Appearance, Library, Privacy, About.
/// Storage lives in the Tools tab; Albums/tags/journal lives in Albums.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.active = true});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final scheme = Theme.of(context).colorScheme;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: const [ThemeModeButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          heading('Appearance'),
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
          const SizedBox(height: 16),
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
          heading('Library'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('Home folders'),
                  subtitle: Text(gallery.homeFolderLabel),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showHomeFoldersSheet(context, gallery),
                ),
                ListTile(
                  leading: const Icon(Icons.grid_view_rounded),
                  title: const Text('Grid size'),
                  subtitle: Text('${gallery.columns} columns'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      for (final n in [3, 4, 5, 7])
                        ChoiceChip(
                          label: Text('$n'),
                          selected: gallery.columns == n,
                          onSelected: (_) => gallery.setColumns(n),
                        ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.sort_rounded),
                  title: const Text('Default sort'),
                  subtitle: Text(gallery.sort.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (sheet) => SafeArea(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final sort in SortMode.values)
                            ListTile(
                              leading: Icon(
                                gallery.sort == sort
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                              ),
                              title: Text(sort.label),
                              onTap: () {
                                gallery.setSort(sort);
                                Navigator.pop(sheet);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          heading('Privacy'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('App lock'),
                  subtitle: Text(
                    gallery.hasPin
                        ? 'Require your PIN when Moss opens'
                        : 'Set a PIN in the Locked folder first',
                  ),
                  value: gallery.appLock,
                  onChanged: gallery.hasPin ? gallery.setAppLock : null,
                ),
                SwitchListTile(
                  title: const Text('Device unlock'),
                  subtitle: const Text(
                    'Allow fingerprint or face unlock for the locked folder',
                  ),
                  value: gallery.deviceUnlock,
                  onChanged: gallery.setDeviceUnlock,
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Locked folder'),
                  subtitle: Text('${gallery.locked.length} locked items'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => pushMoss(context, const LockedScreen()),
                ),
              ],
            ),
          ),
          heading('About'),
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
                          'Build $kMossBuild  \u00b7  Offline gallery',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Diagnostics & logs'),
              subtitle: const Text('App log \u2014 helpful when reporting a bug'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pushMoss(context, const LogsScreen()),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Moss is fully offline \u2014 no account, no cloud, no uploads.',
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
