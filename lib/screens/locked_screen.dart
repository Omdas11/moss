import 'preview.dart';
import 'private_tools.dart';
import '../services/vault.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';

/// PIN-protected locked folder. Items here are stored as files in the app's
/// private folder — they do not appear in the system gallery or in Moss's
/// main grid. Unlocking moves them back to the gallery.
class LockedScreen extends StatefulWidget {
  const LockedScreen({super.key});

  @override
  State<LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends State<LockedScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Vault.shield(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pinController.clear();
      setState(() => _unlocked = false);
    }
  }

  String? album;
  bool _unlocked = false;
  final _pinController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Vault.shield(false);
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gallery = context.watch<GalleryProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Locked folder'),
        actions: [
          if (gallery.hasPin && !_unlocked && gallery.deviceUnlock)
            IconButton(
              icon: const Icon(Icons.fingerprint),
              onPressed: () async {
                if (await Vault.authenticate() && mounted) {
                  setState(() => _unlocked = true);
                }
              },
            ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Locked items are hidden from the gallery behind your PIN. '
                'Unlocking moves them back.',
              ),
            ),
          ),
          Expanded(
            child: !gallery.hasPin
          ? _SetPinView(
              onSet: (pin) async {
                await gallery.setPin(pin);
                setState(() => _unlocked = true);
              },
            )
          : !_unlocked
          ? _EnterPinView(
              error: _error,
              onSubmit: (pin) {
                if (gallery.verifyPin(pin)) {
                  setState(() {
                    _unlocked = true;
                    _error = null;
                  });
                } else {
                  setState(() => _error = 'Wrong PIN. Try again.');
                }
              },
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const PrivateTools(),
                SwitchListTile(
                  title: const Text("Lock all of Moss"),
                  value: gallery.appLock,
                  onChanged: gallery.setAppLock,
                ),
                SwitchListTile(
                  title: const Text('Allow device unlock'),
                  subtitle: const Text(
                    'Biometrics or device credential on Android 10+',
                  ),
                  value: gallery.deviceUnlock,
                  onChanged: (v) async {
                    if (!v || await Vault.authenticate()) {
                      await gallery.setDeviceUnlock(v);
                    }
                  },
                ),
                const Text(
                  'Keep a separate backup before uninstalling. You need the archive passphrase to restore.',
                ),
                const Text(
                  'These photos are hidden from the gallery. '
                  'Unlocking moves them back.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: album == null,
                      onSelected: (_) => setState(() => album = null),
                    ),
                    for (final name
                        in gallery.locked
                            .map((e) => e.album)
                            .where((e) => e.isNotEmpty)
                            .toSet())
                      ChoiceChip(
                        label: Text(name),
                        selected: album == name,
                        onSelected: (_) => setState(() => album = name),
                      ),
                  ],
                ),
                const Text('Hold an item to assign a private album.'),
                for (final item in gallery.locked.where(
                  (e) => album == null || e.album == album,
                ))
                  Card(
                    child: ListTile(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => VaultPreview(item)),
                      ),
                      onLongPress: () async {
                        final name = await input(
                          context,
                          'Private album · blank to remove',
                        );
                        if (name != null && _unlocked && mounted) {
                          await gallery.privateAlbum(item, name);
                          if (mounted) setState(() => album = null);
                        }
                      },
                      leading: Icon(item.isVideo ? Icons.movie : Icons.image),
                      title: Text(item.title),
                      subtitle: Text(GalleryProvider.formatBytes(item.size)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.lock_open),
                            tooltip: 'Move back to gallery',
                            onPressed: () async {
                              final ok = await gallery.unlockAsset(item);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Moved back to gallery.'
                                          : 'Could not unlock.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_forever),
                            tooltip: 'Delete forever',
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: const Text('Delete forever?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true && _unlocked) {
                                await gallery.deleteLockedItemPermanently(item);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SetPinView extends StatefulWidget {
  const _SetPinView({required this.onSet});

  final Future<void> Function(String pin) onSet;

  @override
  State<_SetPinView> createState() => _SetPinViewState();
}

class _SetPinViewState extends State<_SetPinView> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock, size: 48),
          const SizedBox(height: 16),
          const Text(
            'Set a 4-digit PIN for your locked folder',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            decoration: const InputDecoration(labelText: 'PIN (4 digits)'),
          ),
          TextField(
            controller: _confirm,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            decoration: const InputDecoration(labelText: 'Confirm PIN'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (_pin.text.length != 4) {
                setState(() => _error = 'PIN must be 4 digits.');
                return;
              }
              if (_pin.text != _confirm.text) {
                setState(() => _error = 'PINs do not match.');
                return;
              }
              await widget.onSet(_pin.text);
            },
            child: const Text('Set PIN'),
          ),
          const SizedBox(height: 12),
          const Text(
            'The PIN is stored only on this phone as a hash. '
            'If you forget it, locked photos cannot be recovered — '
            'there is no reset, because there is no account or cloud.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _EnterPinView extends StatelessWidget {
  const _EnterPinView({required this.error, required this.onSubmit});

  final String? error;
  final void Function(String pin) onSubmit;

  @override
  Widget build(BuildContext context) {
    final pin = TextEditingController();
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock, size: 48),
          const SizedBox(height: 16),
          const Text(
            'Enter your 4-digit PIN',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            decoration: const InputDecoration(labelText: 'PIN'),
            onSubmitted: onSubmit,
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => onSubmit(pin.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
  }
}
