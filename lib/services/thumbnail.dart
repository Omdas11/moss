import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:photo_manager/photo_manager.dart';

import 'diagnostics.dart';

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

  /// Assets whose thumbnail already failed this session (typically a
  /// video MediaMetadataRetriever cannot frame). They render the
  /// placeholder immediately instead of retrying Glide on every
  /// scroll pass and spamming the diagnostics log.
  static final Set<String> _failed = {};
  static int _failureCount = 0;

  // 1x1 transparent PNG, decoded as the placeholder image.
  static const _placeholderPng = <int>[
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0,
    0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10,
    73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45,
    180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
  ];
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
    void _noteFailure() {
      if (!_failed.add(asset.id)) return;
      _failureCount++;
      // Summarise: first failure in full, then only powers of ten.
      if (_failureCount == 1 || _failureCount % 25 == 0) {
        MossLog().log(
          'thumbnail',
          '$_failureCount thumbnail(s) could not be read '
          '(placeholder shown, no retry this session)',
        );
      }
    }

    Future<ui.Codec> placeholder() async =>
        decode(await ui.ImmutableBuffer.fromUint8List(
          Uint8List.fromList(_placeholderPng),
        ));
    Future<ui.Codec> load() async {
      try {
        await Future<void>.delayed(Duration.zero);
        if (detached || _failed.contains(asset.id)) {
          return await placeholder();
        }
        final bytes = await asset.thumbnailDataWithSize(
          ThumbnailSize.square(pixels),
          quality: 85,
          cancelToken: token,
        );
        if (bytes == null) {
          _noteFailure();
          return await placeholder();
        }
        if (detached) return await placeholder();
        return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
      } catch (_) {
        // Degrade to the placeholder tile. Never surface this as a
        // widget error: a broken video frame is not an app failure.
        if (!detached) _noteFailure();
        return placeholder();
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
