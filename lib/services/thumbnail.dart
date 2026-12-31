import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:photo_manager/photo_manager.dart';

int thumbnailBucket(double pixels) => pixels <= 160
    ? 160
    : pixels <= 320
    ? 320
    : 512;

/// Keep the Flutter image cache keyed by version as well as size. Android's
/// photo_manager backend cannot cancel an active Glide request. Drop queued
/// requests and avoid decoding bytes returned after the last listener left.
class GridThumbnail extends ImageProvider<GridThumbnail> {
  const GridThumbnail(this.asset, this.pixels);
  final AssetEntity asset;
  final int pixels;
  @override
  bool operator ==(Object other) =>
      other is GridThumbnail &&
      other.asset.id == asset.id &&
      other.asset.modifiedDateSecond == asset.modifiedDateSecond &&
      other.pixels == pixels;
  @override
  int get hashCode => Object.hash(asset.id, asset.modifiedDateSecond, pixels);
  @override
  Future<GridThumbnail> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(
    GridThumbnail key,
    ImageDecoderCallback decode,
  ) {
    final token = PMCancelToken();
    bool detached = false, done = false;
    Future<ui.Codec> load() async {
      try {
        await Future<void>.delayed(Duration.zero);
        if (detached) throw StateError('Thumbnail left viewport');
        final bytes = await asset.thumbnailDataWithSize(
          ThumbnailSize.square(pixels),
          quality: 85,
          cancelToken: token,
        );
        if (bytes == null || detached)
          throw StateError('Thumbnail unavailable');
        return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
      } finally {
        done = true;
      }
    }

    final stream = MultiFrameImageStreamCompleter(codec: load(), scale: 1);
    stream.addOnLastListenerRemovedCallback(() {
      if (done) return;
      detached = true;
      if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS)
        token.cancelRequest();
    });
    return stream;
  }
}
