import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/i18n/lang.dart';
import 'motion.dart';

/// Asks "Are you sure?" and returns true only if the user confirms.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(tr('Cancel'), style: TextStyle(color: AppColors.textMuted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            confirmLabel,
            style: TextStyle(
              color: destructive ? AppColors.critical : AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Short message at the bottom of the screen.
void showMessage(BuildContext context, String message, {bool error = false}) {
  // Inside a bottom sheet or dialog a snackbar is drawn BEHIND it, so the user never sees the error.
  // There, show the same message on top of everything instead.
  if (ModalRoute.of(context) is PopupRoute) {
    _showOnTop(context, message, error);
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: error
          ? ShakeIn(child: Row(children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ]))
          : Row(children: [
              const AnimatedCheck(size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ]),
      backgroundColor: error ? AppColors.critical : AppColors.header,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ));
}

OverlayEntry? _topMessage;

void _showOnTop(BuildContext context, String message, bool error) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _topMessage?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.paddingOf(ctx).top + 12,
      child: Material(
        color: error ? AppColors.critical : AppColors.header,
        elevation: 6,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (_topMessage == entry) _topMessage = null;
            if (entry.mounted) entry.remove();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(child: Text(message, style: const TextStyle(color: Colors.white))),
            ]),
          ),
        ),
      ),
    ),
  );
  _topMessage = entry;
  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 3), () {
    if (_topMessage == entry) _topMessage = null;
    if (entry.mounted) entry.remove();
  });
}
