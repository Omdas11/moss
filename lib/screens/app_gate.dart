import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/gallery_provider.dart';
import '../services/vault.dart';

class AppGate extends StatefulWidget {
  final Widget child;
  const AppGate(this.child, {super.key});
  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  bool unlocked = false;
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
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(() => unlocked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.select<GalleryProvider, (bool, bool, bool)>(
      (g) => (g.ready, g.appLock, g.deviceUnlock),
    );
    if (!state.$1) return const ColoredBox(color: Colors.black);
    if (!state.$2 || unlocked) return widget.child;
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
                        setState(() => unlocked = true);
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
