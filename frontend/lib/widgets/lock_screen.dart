import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/app_lock.dart';
import '../core/i18n/lang.dart';

/// Covers the app until the fingerprint / face / phone PIN check succeeds.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AppLock.instance.unlock());
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: AppColors.header,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(color: Colors.white.withAlpha(28), shape: BoxShape.circle),
                  child: const Icon(Icons.fingerprint_rounded, color: Colors.white, size: 56),
                ),
                const SizedBox(height: 24),
                Text(tr('App locked'),
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(tr('Use your fingerprint, face or phone PIN to open your health data.'),
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.4)),
                const SizedBox(height: 28),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.card,
                    foregroundColor: AppColors.deep,
                    minimumSize: const Size(220, 52),
                  ),
                  onPressed: AppLock.instance.unlock,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(tr('Unlock'), style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
