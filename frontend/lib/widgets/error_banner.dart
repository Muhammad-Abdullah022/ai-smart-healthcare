import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'motion.dart';

/// Red box with an error message, shown inside forms.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    // Shakes and buzzes once when it appears, so the user notices what went wrong.
    return ShakeIn(
      key: ValueKey(message),
      child: Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.criticalTint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: AppColors.critical),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(color: AppColors.critical))),
        ],
      ),
    ),
    );
  }
}
