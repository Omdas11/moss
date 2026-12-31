import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../providers/timeline.dart';
import '../widgets.dart';
import 'viewer_screen.dart';

class PagedGrid extends StatelessWidget {
  const PagedGrid(this.source, this.view, this.columns, {super.key});
  final Timeline source;
  final MossView view;
  final int columns;
  @override
  Widget build(BuildContext context) {
    final list = view == MossView.list;
    final width = list
        ? 1
        : view == MossView.compact
        ? 5
        : columns;
    final layout = source.rows(width);
    return SliverLayoutBuilder(
      builder: (context, c) {
        final gap = view == MossView.compact ? 4.0 : 8.0;
        final height = list ? 92.0 : (c.crossAxisExtent - 32 + gap) / width;
        return SliverVariedExtentList(
          itemExtentBuilder: (i, _) => i >= layout.length
              ? null
              : layout[i].day != null
              ? 48
              : height,
          delegate: _Rows(
            layout.length,
            source.days.length * 48.0 +
                (layout.length - source.days.length) * height,
            (context, i) {
              final row = layout[i];
              if (row.day != null)
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      GalleryProvider.formatDate(row.day!),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                );
              return Padding(
                padding: list
                    ? EdgeInsets.zero
                    : EdgeInsets.fromLTRB(16 - gap / 2, 0, 16 - gap / 2, gap),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int j = 0; j < width; j++)
                      Expanded(
                        child: j >= row.count
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: list ? 0 : gap / 2,
                                ),
                                child: _Cell(source, row.start + j, list),
                              ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.source, this.index, this.list);
  final Timeline source;
  final int index;
  final bool list;
  @override
  Widget build(BuildContext context) => FutureBuilder<List<AssetEntity>>(
    future: source.page(index),
    builder: (context, snapshot) {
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
    return AssetThumb(
      asset: asset,
      size: 100,
      selected: state.$1,
      isFavourite: state.$2,
      onTap: open,
      onLongPress: select,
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
