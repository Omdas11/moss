import 'screens/app_gate.dart';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/gallery_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/albums_screen.dart';
import 'screens/photos_screen.dart';
import 'screens/profile_screen.dart';
import 'widgets.dart';
import 'screens/search_screen.dart';
import 'screens/tools_screen.dart';
import 'services/diagnostics.dart';
import 'services/thumbnail.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // ~2.35 MiB per measured viewport, allowing several screens and zoom.
  imageCache.maximumSizeBytes = 48 * 1024 * 1024;
  // A widget that throws during build renders as a blank grey screen in
  // release mode (v1.1.0 Photos tab). Never let that happen silently
  // again: log every widget/provider error, and replace the failed
  // subtree with a visible error screen that offers a retry.
  FlutterError.onError = (details) {
    MossLog().log(
      'error',
      'Widget error: ${details.exceptionAsString()}',
      level: 'error',
    );
    FlutterError.presentError(details);
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    MossLog().log('error', 'Uncaught error: $error', level: 'error');
    return true;
  };
  ErrorWidget.builder = (details) => _TabErrorView(details: details);
  MossLog().log('app', 'Moss $kMossVersion+$kMossBuild started');
  runApp(const MossApp());
}

/// Incremented when the user taps "Try again" on a tab error screen:
/// the shell remounts the tab screens, so a transient failure recovers
/// instead of staying blank.
class MossErrorRecovery {
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static void requestRebuild() => tick.value++;
}

/// Shown in place of any widget subtree that fails to build, instead of
/// Flutter's blank grey box. Includes the error and a retry button.
class _TabErrorView extends StatelessWidget {
  const _TabErrorView({required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Something went wrong in this tab',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              details.exceptionAsString(),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: MossErrorRecovery.requestRebuild,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class MossApp extends StatelessWidget {
  const MossApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()..load()),
        ChangeNotifierProvider(
          create: (_) {
            final gallery = GalleryProvider();
            // Overlap one visible row with building the native day index.
            gallery.warmFirstRow = (assets) {
              if (!context.mounted || gallery.photosView == MossView.list)
                return;
              final compact = gallery.photosView == MossView.compact;
              final columns = compact ? 5 : gallery.columns;
              const gap = 2.0;
              final view = View.of(context);
              final tile =
                  (view.physicalSize.width -
                      (gap * (columns - 1)) * view.devicePixelRatio) /
                  columns;
              for (final asset in assets.take(columns)) {
                precacheImage(
                  GridThumbnail(asset, thumbnailBucket(tile)),
                  context,
                  onError: (_, _) {},
                );
              }
            };
            return gallery..init();
          },
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          final brightness = MediaQuery.platformBrightnessOf(context);
          return MaterialApp(
            title: 'Moss',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.resolve(brightness),
            builder: (_, child) => Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(child: MossBackdrop()),
                AppGate(child!),
              ],
            ),
            home: const MainShell(),
          );
        },
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed)
      context.read<GalleryProvider>().scheduleRefresh();
  }

  void _select(int i) {
    // Albums/Search use the catalog; Tools renders from cached counts
    // only and must not trigger a full catalog load (Phase 3).
    context.read<GalleryProvider>().needCatalog(i == 1 || i == 3);
    setState(() => _index = i);
  }

  int _index = 0;

  void _goToPhotos() => _select(0);

  @override
  Widget build(BuildContext context) {
    final state = context.select<GalleryProvider, (bool, String?)>(
      (g) => (g.timeline != null && !g.catalogReady, g.catalogError),
    );
    final secondary = switch (_index) {
      2 => const ToolsScreen(),
      1 || 3 when state.$1 => _CatalogPlaceholder(
        title: _index == 3 ? 'Search' : 'Albums',
        error: state.$2,
        onRetry: context.read<GalleryProvider>().loadCatalog,
      ),
      1 => AlbumsScreen(onGoToPhotos: _goToPhotos),
      3 => const SearchScreen(),
      _ => const SizedBox.shrink(),
    };
    final selecting = context.select<GalleryProvider, bool>(
      (g) => g.selected.isNotEmpty,
    );
    return PopScope(
      canPop: !selecting && _index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (selecting) {
          context.read<GalleryProvider>().clearSelection();
        } else {
          _select(0);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: ValueListenableBuilder<int>(
          valueListenable: MossErrorRecovery.tick,
          builder: (_, tick, _) => IndexedStack(
            key: ValueKey(tick),
            index: _index == 0 ? 0 : 1,
            children: [
              TickerMode(enabled: _index == 0, child: const PhotosScreen()),
              secondary,
            ],
          ),
        ),
        bottomNavigationBar: selecting
            ? const _FloatingDock(child: SelectionActionBar())
            : _FloatingDock(
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  height: 64,
                selectedIndex: _index,
                onDestinationSelected: _select,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.photo_library_outlined),
                    selectedIcon: Icon(Icons.photo_library_rounded),
                    label: 'Photos',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.folder_outlined),
                    selectedIcon: Icon(Icons.folder_rounded),
                    label: 'Albums',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.handyman_outlined),
                    selectedIcon: Icon(Icons.handyman_rounded),
                    label: 'Tools',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.search_rounded),
                    label: 'Search',
                  ),
                ],
                ),
              ),
      ),
    );
  }
}

/// Shown while the Albums/Search catalog loads: the tab title and layout
/// appear at once with placeholder tiles, instead of a full-tab spinner
/// (Phase 1). After the first load the catalog is cached, so switching
/// tabs does not show this again unless the media changed.
class _CatalogPlaceholder extends StatelessWidget {
  const _CatalogPlaceholder({
    required this.title,
    required this.error,
    required this.onRetry,
  });

  final String title;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [SettingsButton()]),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error == null) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              error ?? 'Loading your library…',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton(
                onPressed: onRetry,
                child: const Text('Retry loading library'),
              ),
            )
          else
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 16,
                      childAspectRatio: 1.4,
                    ),
                itemCount: 6,
                itemBuilder: (_, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


/// Floating semi-transparent navigation dock: content scrolls behind
/// it, blur keeps labels readable. Selection bar uses the same dock.
class _FloatingDock extends StatelessWidget {
  const _FloatingDock({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainer.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: .5),
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
