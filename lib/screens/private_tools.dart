import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/gallery_provider.dart';
import '../services/vault.dart';

Future<String?> input(
  BuildContext context,
  String label, {
  bool secret = false,
}) async {
  var value = '';
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(label),
      content: TextField(
        autofocus: true,
        obscureText: secret,
        onChanged: (s) => value = s,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, value.trim()),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

Future<void> task(BuildContext context, Future<void> Function() action) async {
  final messages = ScaffoldMessenger.of(context);
  try {
    await action();
  } catch (_) {
    if (messages.mounted) {
      messages.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not finish. Check permissions, password and free space.',
          ),
        ),
      );
    }
  }
}

/// Private camera: the shot goes straight into the locked vault and
/// never reaches the gallery. Shared by Locked folder and Tools tab.
Future<void> runPrivateCamera(BuildContext context) async {
  final g = context.read<GalleryProvider>();

  final devices = await availableCameras();
  if (!context.mounted) return;
  final camera = CameraController(
      devices.first,
      ResolutionPreset.high,
      enableAudio: false,
  );
  try {
      await camera.initialize();
      if (!context.mounted) return;
      final shot = await showDialog<XFile>(
        context: context,
        builder: (c) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: CameraPreview(camera)),
              IconButton(
                icon: const Icon(Icons.camera),
                onPressed: () async {
                  final f = await camera.takePicture();
                  if (c.mounted) {
                    Navigator.pop(c, f);
                  } else {
                    await File(f.path).delete();
                  }
                },
              ),
            ],
          ),
        ),
      );
      if (shot != null) {
        try {
          await g.capturePrivate(File(shot.path));
        } finally {
          await File(shot.path).delete();
        }
      }
  } finally {
      await camera.dispose();
  }
}

class PrivateTools extends StatefulWidget {
  const PrivateTools({super.key});
  @override
  State<PrivateTools> createState() => _PrivateToolsState();
}

class _PrivateToolsState extends State<PrivateTools> {
  bool busy = false;
  Future<void> run(String op) async {
    final g = context.read<GalleryProvider>();
    setState(() => busy = true);
    await task(context, () async {
      if (op == 'camera') {
        await runPrivateCamera(context);
        return;
      }
      if (op == 'upgrade') {
        await g.migrateLegacy();
        return;
      }
      final password = await input(
        context,
        'Archive passphrase · 12+ characters',
        secret: true,
      );
      if (password == null) return;
      if (password.length < 12) throw const FormatException();
      if (op == 'backup') {
        final zip = File(
          '${(await getTemporaryDirectory()).path}/moss-${DateTime.now().microsecondsSinceEpoch}.zip',
        );
        final snapshot = g.locked.toList();
        await Vault.channel.invokeMethod('backup', {
          'path': zip.path,
          'password': password,
          'files': snapshot.map((e) => e.filePath).toList(),
          'metadata': jsonEncode(snapshot.map((e) => e.toJson()).toList()),
        });
        await SharePlus.instance.share(ShareParams(files: [XFile(zip.path)]));
      } else {
        final pick = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['zip'],
        );
        if (pick.isEmpty) return;
        await g.restoreArchive(pick.single.path!, password);
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.watch<GalleryProvider>();
    if (Vault.blocked.contains('locked')) {
      return const Text(
        'Vault index unavailable. Keep this installation and its files for recovery.',
      );
    }
    if (busy) return const LinearProgressIndicator();
    return Wrap(
      children: [
        TextButton.icon(
          icon: const Icon(Icons.camera_alt_outlined),
          onPressed: () => run('camera'),
          label: const Text('Private camera'),
        ),
        if (g.locked.any((e) => !e.filePath.endsWith('.moss')))
          TextButton(
            onPressed: () => run('upgrade'),
            child: const Text('Encrypt legacy files'),
          ),
        if (g.locked.isNotEmpty)
          TextButton(
            onPressed: () => run('backup'),
            child: const Text('Export encrypted ZIP'),
          ),
        TextButton(
          onPressed: () => run('restore'),
          child: const Text('Import backup'),
        ),
      ],
    );
  }
}
