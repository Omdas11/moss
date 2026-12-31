import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../providers/timeline.dart';
import '../theme.dart';
import '../widgets.dart';
import 'viewer_screen.dart';

typedef _Day = ({DateTime date, double offset, int first, int count});

/// The prefix offsets also drive the scrollbar. Computing them once per
/// layout avoids walking the full list of dates on every scroll tick.
class GridMetrics {
  GridMetrics(
    this.source,
    MossView view,
    int columns,
    double width,
    double scale,
  ) : list = view == MossView.list,
      lanes = view == MossView.list
          ? 1
          : view == MossView.compact
          ? 5
          : columns,
      heading = math.max(48, scale + 20) {
    tile = list
        ? math.max(92, scale * 3 + 28)
        : (width + MossStyle.gap) / lanes;
    var first = 0;
    for (final e in source.days.entries) {
      days.add((date: e.key, offset: extent, first: first, count: e.value));
      extent += heading + (e.value / lanes).ceil() * tile;
      first += e.value;
    }
    extent += ((source.count - first) / lanes).ceil() * tile;
  }
  final Timeline source;
  final bool list;
  final int lanes;
  final double heading;
  late final double tile;
  double extent = 0;
  final days = <_Day>[];
  int dayIndex(double y) {
    int lo = 0, hi = days.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (days[mid].offset <= y) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo - 1;
  }
}

class PagedGrid extends StatelessWidget {
  const PagedGrid(this.metrics, {super.key});
  final GridMetrics metrics;
  @override
  Widget build(BuildContext context) {
    final m = metrics, source = m.source, width = m.lanes;
    final layout = source.rows(width);
    Widget rowAt(BuildContext context, int i) {
      final row = layout[i];
      if (row.day != null) return _Heading(source, row.day!, row.start);
      return Padding(
        padding: EdgeInsets.only(bottom: m.list ? 0 : MossStyle.gap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int j = 0; j < width; j++) ...[
              if (j > 0) const SizedBox(width: MossStyle.gap),
              Expanded(
                child: j >= row.count
                    ? const SizedBox.shrink()
                    : _Cell(source, row.start + j, m.list),
              ),
            ],
          ],
        ),
      );
    }

    // Large imports and non-date sorts have uniform rows. Let Flutter
    // jump directly to an index instead of summing individual extents.
    if (m.days.length <= 1) {
      final skip = m.days.length;
      return SliverMainAxisGroup(
        slivers: [
          if (skip == 1)
            SliverToBoxAdapter(
              child: SizedBox(height: m.heading, child: rowAt(context, 0)),
            ),
          SliverFixedExtentList.builder(
            itemExtent: m.tile,
            itemCount: layout.length - skip,
            itemBuilder: (ctx, i) => rowAt(ctx, i + skip),
          ),
        ],
      );
    }
    return SliverVariedExtentList(
      itemExtentBuilder: (i, _) => i >= layout.length
          ? null
          : layout[i].day != null
          ? m.heading
          : m.tile,
      delegate: _Rows(layout.length, m.extent, rowAt),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.source, this.day, this.start);
  final Timeline source;
  final DateTime day;
  final int start;
  @override
  Widget build(BuildContext context) {
    final count = source.days[day]!;
    final label = GalleryProvider.formatDate(day);
    final c = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Semantics(
        button: true,
        label: 'Select day, $label, $count items',
        child: InkWell(
          onTap: () async {
            final g = context.read<GalleryProvider>();
            final items = <AssetEntity>[];
            try {
              for (int i = start; i < start + count;) {
                final page = await source.page(i);
                if (!context.mounted || page.isEmpty) return;
                final offset = i % pageLength;
                final n = math.min(page.length - offset, start + count - i);
                items.addAll(page.getRange(offset, offset + n));
                i += n;
              }
              g.selectRange(
                items,
                remove: items.every((a) => g.selected.contains(a.id)),
              );
            } catch (_) {
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not select this day.')),
                );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MossStyle.inset),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  '$count',
                  style: MossStyle.caption.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: c.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Positioned over the viewport, below the toolbar. The natural header pushes
/// the preceding one away without creating one sliver per day.
class GridOverlay extends StatefulWidget {
  const GridOverlay(this.metrics, this.scroll, {super.key});
  final GridMetrics metrics;
  final ScrollController scroll;
  @override
  State<GridOverlay> createState() => _GridOverlayState();
}

class _GridOverlayState extends State<GridOverlay> {
  bool dragging = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.metrics, scroll = widget.scroll;
    if (m.days.isEmpty) return const SizedBox();
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(
        listenable: scroll,
        builder: (context, _) {
          if (!scroll.hasClients ||
              !scroll.position.hasContentDimensions ||
              scroll.position.maxScrollExtent <= 0)
            return const SizedBox();
          final max = scroll.position.maxScrollExtent;
          final offset =
              scroll.offset -
              max -
              scroll.position.viewportDimension +
              m.extent;
          final index = m.dayIndex(offset);
          final day = m.days[math.max(index, 0)];
          final top = index + 1 < m.days.length
              ? math.min(0.0, m.days[index + 1].offset - offset - m.heading)
              : 0.0;
          final travel = math.max(1.0, box.maxHeight - 56 - m.heading);
          final y = m.heading + (scroll.offset / max).clamp(0.0, 1.0) * travel;
          final c = Theme.of(context).colorScheme;
          return ClipRect(
            child: Stack(
              children: [
                if (index >= 0)
                  Positioned(
                    top: top,
                    left: 0,
                    right: 0,
                    height: m.heading,
                    child: RepaintBoundary(
                      child: _Heading(m.source, day.date, day.first),
                    ),
                  ),
                if (max > box.maxHeight && (scroll.offset > 25 || dragging))
                  Positioned(
                    right: 0,
                    top: y,
                    child: Row(
                      children: [
                        if (dragging)
                          Material(
                            color: c.inverseSurface,
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              child: Text(
                                GalleryProvider.formatMonthYear(
                                  day.date.year,
                                  day.date.month,
                                ),
                                style: TextStyle(color: c.onInverseSurface),
                              ),
                            ),
                          ),
                        Semantics(
                          label: 'Scroll by month',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) =>
                                setState(() => dragging = true),
                            onVerticalDragUpdate: (d) => scroll.jumpTo(
                              (scroll.offset + d.delta.dy * max / travel).clamp(
                                0.0,
                                max,
                              ),
                            ),
                            onVerticalDragEnd: (_) =>
                                setState(() => dragging = false),
                            onVerticalDragCancel: () =>
                                setState(() => dragging = false),
                            child: SizedBox(
                              width: 48,
                              height: 56,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Material(
                                  color: c.primary,
                                  elevation: 0,
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(16),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 3,
                                    ),
                                    child: Icon(
                                      Icons.unfold_more_rounded,
                                      size: 20,
                                      color: c.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.source, this.index, this.list);
  final Timeline source;
  final int index;
  final bool list;
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AssetEntity>>(
      future: source.page(index),
      builder: (context, snapshot) {
        final hit = source.cached(index);
        if (hit != null) return _Photo(hit, index, source, list);
        if (snapshot.hasError)
          return IconButton(
            onPressed: context.read<GalleryProvider>().refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh photos',
          );
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.data == null ||
            snapshot.data!.isEmpty)
          return const SkeletonTile();
        final a = snapshot.data![index % pageLength];
        return _Photo(a, index, source, list);
      },
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo(this.asset, this.index, this.source, this.list);
  final AssetEntity asset;
  final int index;
  final Timeline source;
  final bool list;
  @override
  Widget build(BuildContext context) {
    final state = context.select<GalleryProvider, (bool, bool)>(
      (g) => (g.selected.contains(asset.id), g.isFavourite(asset.id)),
    );
    final g = context.read<GalleryProvider>();
    void select() => g.toggleSelect(asset.id, asset);
    void open() {
      if (g.selected.isNotEmpty) {
        select();
        return;
      }
      pushMoss(
        context,
        ViewerScreen(items: [asset], initialIndex: index, timeline: source),
      );
    }

    if (list)
      return AssetListRow(
        asset: asset,
        selected: state.$1,
        onTap: open,
        onLongPress: select,
      );
    return MetaData(
      metaData: (source, index),
      child: GestureDetector(
        onLongPressStart: (_) {
          select();
        },
        onLongPressMoveUpdate: (d) {
          final hit = HitTestResult();
          WidgetsBinding.instance.hitTestInView(
            hit,
            d.globalPosition,
            View.of(context).viewId,
          );
          for (final h in hit.path) {
            final target = h.target;
            if (target is! RenderMetaData) continue;
            final data = target.metaData;
            if (data is! (Timeline, int) ||
                data.$1 != source ||
                data.$2 == index)
              continue;
            final lo = math.min(index, data.$2), hi = math.max(index, data.$2);
            final remove = !g.selected.contains(asset.id);
            final items = <AssetEntity>[];
            for (int i = lo; i <= hi; i++) {
              final a = source.cached(i);
              if (a != null && g.selected.contains(a.id) == remove)
                items.add(a);
            }
            if (items.isNotEmpty) g.selectRange(items, remove: remove);
            break;
          }
        },
        child: Hero(
          tag: 'moss-grid-${asset.id}',
          child: AssetThumb(
            asset: asset,
            size: 100,
            selected: state.$1,
            isFavourite: state.$2,
            onTap: open,
          ),
        ),
      ),
    );
  }
}

class _Rows extends SliverChildBuilderDelegate {
  _Rows(int count, this.extent, NullableIndexedWidgetBuilder builder)
    : super(builder, childCount: count);
  final double extent;
  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => extent;
}
