import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../providers/theme_provider.dart';
import '../services/diagnostics.dart';
import '../services/vault.dart';
import '../theme.dart';
import '../widgets.dart';
import 'locked_screen.dart';
import 'logs_screen.dart';

/// Settings (Phase 4 order): Appearance, Library, Privacy, About.
/// Storage lives in the Tools tab; Albums/tags/journal lives in Albums.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.active = true});
  final bool active;
  static Offset? _modeTapOrigin;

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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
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
                  onTap: (origin) => circularThemeReveal(
                    context,
                    origin: origin,
                    color: def.background(Theme.of(context).brightness),
                    apply: () => themeProvider.setTheme(def.id),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final mode in MossThemeMode.values)
                Listener(
                  onPointerDown: (e) => _modeTapOrigin = e.position,
                  child: ChoiceChip(
                  avatar: Icon(switch (mode) {
                    MossThemeMode.system => Icons.brightness_auto_outlined,
                    MossThemeMode.light => Icons.light_mode_outlined,
                    MossThemeMode.dark => Icons.dark_mode_outlined,
                  }, size: 18),
                  label: Text(mode.label),
                    selected: themeProvider.mode == mode,
                    onSelected: (_) => circularThemeReveal(
                      context,
                      origin: _modeTapOrigin ??
                          Offset(
                            MediaQuery.sizeOf(context).width / 2,
                            MediaQuery.sizeOf(context).height / 2,
                          ),
                      color: Theme.of(context).colorScheme.surface,
                      apply: () => themeProvider.setMode(mode),
                    ),
                  ),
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Moss background'),
            subtitle: const Text(
              'Theme artwork behind all screens (never in the viewer)',
            ),
            value: themeProvider.mossBackground,
            onChanged: themeProvider.setMossBackground,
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.grid_view_rounded),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Grid size'),
                            Text(
                              '${gallery.columns} columns',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      for (final n in [3, 4, 5, 7]) ...[
                        ChoiceChip(
                          label: Text('$n'),
                          selected: gallery.columns == n,
                          onSelected: (_) => gallery.setColumns(n),
                        ),
                        if (n != 7) const SizedBox(width: 4),
                      ],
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
                  title: const Text('App lock with Android'),
                  subtitle: const Text(
                    'Require fingerprint, face or device PIN when Moss '
                    'opens. Separate from the locked-folder PIN.',
                  ),
                  value: gallery.androidAppLock,
                  onChanged: (v) async {
                    if (v && !await Vault.deviceLockAvailable()) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Set a device PIN, pattern or password in '
                              'Android Settings first, then enable this.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    await gallery.setAndroidAppLock(v);
                  },
                ),
                if (gallery.androidAppLock)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Lock after')),
                        for (final (label, minutes) in [
                          ('Immediately', 0),
                          ('1 min', 1),
                          ('5 min', 5),
                        ]) ...[
                          ChoiceChip(
                            label: Text(label),
                            selected:
                                gallery.appLockTimeoutMinutes == minutes,
                            onSelected: (_) =>
                                gallery.setAppLockTimeout(minutes),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ],
                    ),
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
          heading('Notifications'),
          Card(
            child: SwitchListTile(
              title: const Text('Job and export notifications'),
              subtitle: const Text(
                'Local notifications only: finished scans, indexing, '
                'exports and library problems. No server, nothing '
                'leaves the phone.',
              ),
              value: gallery.notificationsEnabled,
              onChanged: gallery.setNotificationsEnabled,
            ),
          ),
          heading('About'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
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
  final void Function(Offset origin) onTap;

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
        onTapDown: (d) => onTap(d.globalPosition),
        onTap: () {},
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
              GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 3,
                crossAxisSpacing: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final tile in tiles)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: tile,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                ],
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
