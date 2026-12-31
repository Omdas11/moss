import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class Vault {
  static const channel = MethodChannel('moss.tools');
  static final blocked = <String>{};
  static Future<void> _queue = Future.value();
  static Future<void> shield(bool on) => channel.invokeMethod('shield', on);
  /// True when a device PIN/pattern/password (and optionally
  /// biometric) is enrolled, so Android app lock can be enabled.
  static Future<bool> deviceLockAvailable() async {
    try {
      return await channel.invokeMethod<bool>('deviceLockAvailable') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticate() async {
    try {
      return await channel.invokeMethod<bool>('auth') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> seal(File src, File dest) async {
    try {
      await channel.invokeMethod('seal', {'path': src.path, 'out': dest.path});
    } catch (_) {
      if (await dest.exists()) await dest.delete();
      rethrow;
    }
  }

  static Future<File> open(File src) async {
    if (!src.path.endsWith('.moss')) return src;
    final temp = await getTemporaryDirectory();
    final out = File(
      '${temp.path}/moss-preview-${DateTime.now().microsecondsSinceEpoch}.${src.path.split('.').reversed.elementAt(1).split('/').last}',
    );
    try {
      await channel.invokeMethod('open', {'path': src.path, 'out': out.path});
      return out;
    } catch (_) {
      if (await out.exists()) await out.delete();
      rethrow;
    }
  }

  static Future<List> readLocked(File f) async {
    final first = await f.openRead(0, 1).first;
    final raw = first.first == 91
        ? await f.readAsString()
        : await channel.invokeMethod<String>('read', {'path': f.path});
    return jsonDecode(raw!) as List;
  }

  static Future<void> writeIndex(String name, List entries) {
    final data = jsonEncode(entries);
    final next = _queue.then((_) async {
      if (blocked.contains(name)) {
        throw StateError('Preserving unreadable index');
      }
      final path =
          '${(await getApplicationDocumentsDirectory()).path}/moss_$name.json';
      final tmp = File('$path.new');
      if (name == 'locked') {
        await channel.invokeMethod('write', {'path': tmp.path, 'text': data});
      } else {
        await tmp.writeAsString(data, flush: true);
      }
      await tmp.rename(path);
    });
    _queue = next.catchError((Object _) {
      blocked.add(name);
    });
    return next;
  }
}
