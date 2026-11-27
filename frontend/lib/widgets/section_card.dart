import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'motion.dart';

/// A quiet white surface: hairline border and a barely-there shadow.
/// Use one per section; put several items inside with [GroupedList] instead of many cards.
class SectionCard extends StatelessWidget {
  SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    Color? color,
  }) : color = color ?? AppColors.card;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [BoxShadow(color: Color(0x0816324F), blurRadius: 12, offset: Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
    // Cards glide in when the screen opens and shrink a little when pressed.
    return FadeSlideIn(offset: 18, child: onTap == null ? card : Pressable(scale: 0.98, child: card));
  }
}

/// Several rows inside one surface, separated by thin lines — calmer than a stack of cards.
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 68, color: AppColors.border),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One row in a [GroupedList]: icon, title, optional subtitle, optional trailing.
class ListRow extends StatelessWidget {
  ListRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    Color? color,
    Color? tint,
  }) : color = color ?? AppColors.accent, tint = tint ?? AppColors.accentTint;

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final row = InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            IconBadge(icon: icon, color: color, background: tint, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing! else if (onTap != null)
              const Icon(Icons.chevron_right, size: 20, color: Color(0xFFB3BDC9)),
          ],
        ),
      ),
    );
    return onTap == null ? row : Pressable(scale: 0.98, child: row);
  }
}

/// Small rounded icon with a tinted background.
class IconBadge extends StatelessWidget {
  IconBadge({
    super.key,
    required this.icon,
    Color? color,
    Color? background,
    this.size = 44,
  }) : color = color ?? AppColors.accent, background = background ?? AppColors.accentTint;

  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

/// Section heading used on every screen: same size, weight and spacing everywhere.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
