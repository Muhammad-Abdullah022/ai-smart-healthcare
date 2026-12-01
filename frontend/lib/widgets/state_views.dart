import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'app_button.dart';
import 'capsule_loader.dart';
import '../core/i18n/lang.dart';
import 'motion.dart';

/// Shown while data is loading.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Loading...'});

  final String message;

  @override
  Widget build(BuildContext context) {
    // A full screen of data loading -> shimmering placeholder cards; a small area -> the capsule.
    return LayoutBuilder(builder: (context, c) {
      if (c.maxHeight.isFinite && c.maxHeight > 320 && c.maxWidth > 260) {
        return Align(
          alignment: Alignment.topCenter,
          child: SkeletonList(items: (c.maxHeight / 92).floor().clamp(3, 7)),
        );
      }
      return _capsule();
    });
  }

  Widget _capsule() {
    return Center(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CapsuleLoader(),
          const SizedBox(height: 10),
          Text(message, style: TextStyle(color: AppColors.textMuted)),
        ],
      ),
      ),
    );
  }
}

/// Shown when there is nothing to display yet.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: icon,
      iconColor: AppColors.accent,
      iconBackground: AppColors.accentTint,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

/// Shown when something failed, with a "Try again" button.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: Icons.error_outline,
      iconColor: AppColors.critical,
      iconBackground: AppColors.criticalTint,
      title: tr('Something went wrong'),
      message: message,
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: staggered([
            // A friendly little scene: the icon floats while small dots circle it.
            Orbit(
              radius: 52,
              seconds: 10,
              center: FloatingIcon(
                distance: 6,
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: iconBackground,
                  child: Icon(icon, size: 36, color: iconColor),
                ),
              ),
              satellites: [
                for (final (sz, a) in const [(10.0, 0.9), (7.0, 0.55), (12.0, 0.35)])
                  Container(
                    width: sz,
                    height: sz,
                    decoration: BoxDecoration(color: iconColor.withValues(alpha: a), shape: BoxShape.circle),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(title, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              SizedBox(width: 200, child: AppButton(label: actionLabel!, onPressed: onAction)),
            ],
          ]),
        ),
      ),
    );
  }
}
