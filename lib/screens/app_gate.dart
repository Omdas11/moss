import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../services/jobs.dart';
import '../services/vault.dart';

/// App lock gate. Two independent locks:
///  * Moss PIN (existing): requires the locked-folder PIN.
///  * Android app lock (2.4.1): device credential / biometric via
///    BiometricPrompt with device-credential fallback, relocking
///    after the chosen timeout. Returning from a system picker,
///    camera or share sheet gets a short grace (see shouldRelock).
/// The locked-folder PIN remains separate and unchanged.
class AppGate extends StatefulWidget {
  final Widget child;
  const AppGate(this.child, {super.key});
  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  bool unlocked = false;
  bool _androidUnlocked = false;
  bool _prompting = false;
  bool _autoPrompted = false;
  DateTime? _awaySince;
  String? error;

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
    final gallery = context.read<GalleryProvider>();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _awaySince ??= DateTime.now();
      // PIN lock keeps its old behaviour: relock on pause.
      if (gallery.appLock) setState(() => unlocked = false);
    } else if (state == AppLifecycleState.resumed) {
      final away = _awaySince == null
          ? Duration.zero
          : DateTime.now().difference(_awaySince!);
      _awaySince = null;
      if (shouldRelock(
        enabled: gallery.androidAppLock,
        awayFor: away,
        timeoutMinutes: gallery.appLockTimeoutMinutes,
        // A short absence is almost always a system picker, camera
        // or share sheet returning; longer absences are real exits.
        externalFlow: away <= const Duration(seconds: 15),
      )) {
        setState(() {
          _androidUnlocked = false;
          _autoPrompted = false;
        });
      }
    }
  }

  Future<void> _promptAndroidUnlock() async {
    if (_prompting) return;
    _prompting = true;
    final ok = await Vault.authenticate();
    _prompting = false;
    if (ok && mounted) setState(() => _androidUnlocked = true);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.select<GalleryProvider, (bool, bool, bool, bool)>(
      (g) => (g.ready, g.appLock, g.deviceUnlock, g.androidAppLock),
    );
    if (!state.$1) return const ColoredBox(color: Colors.black);
    final pinLocked = state.$2 && !unlocked;
    final androidLocked = state.$4 && !_androidUnlocked;
    if (!pinLocked && !androidLocked) return widget.child;
    if (androidLocked && !pinLocked && !_autoPrompted) {
      // Prompt once per lock episode; the button retries after cancel.
      _autoPrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _promptAndroidUnlock();
      });
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 20),
                if (androidLocked) ...[
                  const Text(
                    'Unlock Moss with Android',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Use fingerprint, face or your device PIN.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _promptAndroidUnlock,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Unlock'),
                  ),
                  if (pinLocked) const SizedBox(height: 24),
                ],
                if (pinLocked) ...[
                  TextField(
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Moss PIN',
                      errorText: error,
                    ),
                    onSubmitted: (value) {
                      if (context.read<GalleryProvider>().verifyPin(value)) {
                        setState(() => unlocked = true);
                      } else {
                        setState(() => error = 'Check your PIN');
                      }
                    },
                  ),
                  if (state.$3)
                    IconButton(
                      icon: const Icon(Icons.fingerprint),
                      onPressed: () async {
                        if (await Vault.authenticate() && mounted) {
                          setState(() {
                            unlocked = true;
                            _androidUnlocked = true;
                          });
                        }
                      },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
