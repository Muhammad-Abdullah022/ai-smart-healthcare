import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../services/doctor_repository.dart';
import '../../widgets/motion.dart';
import 'doctors_screens.dart' show DoctorAvatar;

/// Shared look for the "Chat with doctor" and "Book appointment" sheets.

/// Doctor card at the top of a sheet: photo, name, specialty, fee and an "Online" dot.
class SheetDoctorHeader extends StatelessWidget {
  const SheetDoctorHeader({super.key, required this.doctor, required this.title, this.online = false});
  final Doctor doctor;
  final String title;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final d = doctor;
    final fee = d.fee != null ? 'Rs ${d.fee!.toStringAsFixed(0)}' : (d.government ? 'Govt OPD' : null);
    return FadeSlideIn(
      offset: 12,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            DoctorAvatar(doctor: d, size: 56),
            if (online)
              Positioned(
                right: -1,
                bottom: -1,
                child: PulseRing(
                  color: AppColors.softGreen,
                  size: 18,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                        color: AppColors.softGreen,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2)),
                  ),
                ),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12, fontWeight: FontWeight.w600)),
              Text(d.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              Text([d.specialty, if (d.city.isNotEmpty) d.city].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12.5)),
            ]),
          ),
          if (fee != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                Text(fee, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                Text(d.fee != null ? 'fee' : '',
                    style: TextStyle(color: Colors.white.withAlpha(190), fontSize: 10.5)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// A label above a field ("Your problem").
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: AppColors.primary), const SizedBox(width: 6)],
          Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.deep)),
        ]),
      );
}

/// Soft filled text field used in the sheets.
InputDecoration sheetField(String hint, {IconData? icon}) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: AppColors.card,
      prefixIcon: icon == null ? null : Icon(icon, color: AppColors.accent, size: 20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.border)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.accent, width: 1.6)),
    );

/// An on/off choice in its own rounded card, with an icon (e.g. "Share my health history").
class SheetToggle extends StatelessWidget {
  const SheetToggle({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            color: value ? AppColors.mint : AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: value ? AppColors.green.withAlpha(90) : AppColors.border),
          ),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: value ? AppColors.card : AppColors.background, borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 19, color: AppColors.green),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.deep)),
                Text(subtitle, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3)),
              ]),
            ),
            Switch(value: value, onChanged: onChanged),
          ]),
        ),
      );
}

/// Big gradient button at the bottom of a sheet, with a spinner while sending.
class SheetButton extends StatelessWidget {
  const SheetButton({super.key, required this.label, required this.icon, required this.busy, required this.onTap});
  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: busy ? null : onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: busy ? 0.7 : 1,
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(colors: [AppColors.green, AppColors.header]),
              boxShadow: [BoxShadow(color: AppColors.green.withAlpha(70), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (busy)
                const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              else
                Icon(icon, color: Colors.white),
              const SizedBox(width: 10),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

/// "1 Send request → 2 Pay & upload → 3 Get advice": how an online consultation works.
class ConsultSteps extends StatelessWidget {
  const ConsultSteps({super.key, required this.steps});
  final List<(IconData, String)> steps;

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < steps.length; i++) ...[
        Expanded(
          child: FadeSlideIn(
            index: i,
            offset: 10,
            child: Column(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.green.withAlpha(80)),
                ),
                child: Icon(steps[i].$1, size: 18, color: AppColors.green),
              ),
              const SizedBox(height: 6),
              Text(steps[i].$2,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, height: 1.25, color: AppColors.text, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        if (i < steps.length - 1)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
          ),
      ],
    ]);
  }
}
