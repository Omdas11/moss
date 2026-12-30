import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../providers/gallery_provider.dart';
import '../services/vault.dart';

class VaultPreview extends StatefulWidget {
  final LockedItem item;
  const VaultPreview(this.item, {super.key});
  @override
  State<VaultPreview> createState() => _VaultPreviewState();
}

class _VaultPreviewState extends State<VaultPreview>
    with WidgetsBindingObserver {
  File? file;
  VideoPlayerController? video;
  bool failed = false, hidden = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    try {
      final f = await Vault.open(File(widget.item.filePath));
      if (!mounted || hidden) {
        await clear(f);
        return;
      }
      file = f;
      if (widget.item.isVideo) {
        video = VideoPlayerController.file(f);
        await video!.initialize();
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> clear(File f) async {
    await FileImage(f).evict();
    if (f.path != widget.item.filePath && await f.exists()) await f.delete();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!hidden &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused)) {
      setState(() => hidden = true);
      video?.pause();
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    video?.dispose();
    if (file != null) clear(file!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (hidden) return const ColoredBox(color: Colors.black);
    final v = video;
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.title)),
      body: Center(
        child: failed
            ? const Text('Unable to open this file')
            : file == null || v != null && !v.value.isInitialized
            ? const CircularProgressIndicator()
            : v == null
            ? InteractiveViewer(maxScale: 6, child: Image.file(file!))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: AspectRatio(
                      aspectRatio: v.value.aspectRatio,
                      child: VideoPlayer(v),
                    ),
                  ),
                  VideoProgressIndicator(v, allowScrubbing: true),
                  IconButton(
                    icon: const Icon(Icons.play_circle_outline),
                    onPressed: () => v.value.isPlaying ? v.pause() : v.play(),
                  ),
                ],
              ),
      ),
    );
  }
}
