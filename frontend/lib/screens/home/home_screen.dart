import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/feature_catalog.dart';
import '../../providers/auth_provider.dart';
import '../../services/medicine_repository.dart';
import '../../services/wake_word.dart';
import '../../widgets/motion.dart';
import '../../widgets/offline_banner.dart';
import '../assistant/voice_command_sheet.dart';
import '../../widgets/pulse_line.dart';
import '../../widgets/section_card.dart';
import '../../core/i18n/lang.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Future<List<Dose>> _doses =
      MedicineRepository(context.read<AuthProvider>().repository.api).today().catchError((_) => <Dose>[]);

  @override
  void initState() {
    super.initState();
    // "Hey Health": listen for the wake phrase while this screen is on top (if turned on in Settings).
    WakeWord.instance.load().then((_) {
      if (!mounted) return;
      WakeWord.instance.attach(
        onWake: () => showVoiceCommandSheet(context),
        // Only on the home tab, with no page, sheet or dialog on top (other screens use the mic themselves).
        canListen: () {
          if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
          try {
            return GoRouter.of(context).routerDelegate.currentConfiguration.uri.path == '/home';
          } catch (_) {
            return false;
          }
        },
      );
    });
  }

  @override
  void dispose() {
    WakeWord.instance.detach();
    super.dispose();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return tr('Good morning');
    if (h < 17) return tr('Good afternoon');
    return tr('Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: WakeWord.instance.waiting,
        builder: (context, waiting, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (waiting)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: AppColors.header, borderRadius: BorderRadius.circular(14)),
              child: Text(tr('Say "Hey Health"'),
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          FloatingActionButton(
            tooltip: 'Ask by voice',
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            onPressed: () => showVoiceCommandSheet(context),
            child: Icon(waiting ? Icons.hearing_rounded : Icons.mic_rounded),
          ),
        ]),
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Hero(greeting: _greeting, name: user?.firstName ?? 'there', doses: _doses),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: staggered([
                const OfflineBanner(),
                if (user?.familyMember == true) const _FamilyBanner(),
                const _SosStrip(),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(child: _QuickAction(Icons.sick_outlined, 'Symptoms', 1, AppColors.diagnosis, AppColors.diagnosisTint)),
                    SizedBox(width: 10),
                    Expanded(child: _QuickAction(Icons.medication_outlined, 'Medicines', 35, AppColors.medicine, AppColors.medicineTint)),
                    SizedBox(width: 10),
                    Expanded(child: _QuickAction(Icons.mood, 'Log mood', 24, AppColors.mind, AppColors.mindTint)),
                    SizedBox(width: 10),
                    Expanded(child: _QuickAction(Icons.monitor_heart_outlined, 'Readings', 41, AppColors.records, AppColors.recordsTint)),
                  ],
                ),
                const SizedBox(height: 14),
                _BannerCard(
                  icon: Icons.forum_outlined,
                  title: tr('Online consultations'),
                  subtitle: tr('Chat with a doctor, pay, get your prescription'),
                  onTap: () => context.push('/consultations'),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                      child: _MiniCard(Icons.diversity_3_rounded, 'Family', 'Ammi, Abbu, kids', '/family')),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _MiniCard(Icons.vaccines_outlined, 'Vaccines', 'Child EPI schedule', '/vaccines')),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                      child: _MiniCard(Icons.bloodtype_outlined, 'Blood donors', 'Find or donate', '/blood',
                          color: const Color(0xFFC62828), tint: const Color(0xFFFDECEC))),
                  const SizedBox(width: 10),
                  Expanded(child: _MiniCard(Icons.insights_rounded, 'My week', 'Health summary', '/summary')),
                ]),
                const SizedBox(height: 10),
                _BannerCard(
                  icon: Icons.support_agent_outlined,
                  title: tr('Help & issues'),
                  subtitle: tr('Report a payment, doctor or app problem to the admin'),
                  onTap: () => context.push('/issues'),
                ),
                SectionTitle(tr('Your health areas')),
                for (final m in healthModules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Pressable(
                      scale: 0.98,
                      child: SectionCard(
                      padding: EdgeInsets.zero,
                      child: ListRow(
                        icon: m.icon,
                        title: tr(m.title),
                        subtitle: tr(m.subtitle),
                        color: m.color,
                        tint: m.tint,
                        onTap: () => context.push('/module/${m.id}'),
                      ),
                    ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  tr('Health information only — not a diagnosis. In an emergency call 1122.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one bold moment: deep navy header with a teal heartbeat line.
class _Hero extends StatelessWidget {
  const _Hero({required this.greeting, required this.name, required this.doses});

  final String greeting;
  final String name;
  final Future<List<Dose>> doses;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return LivingGradient(
      padding: EdgeInsets.fromLTRB(20, top + 12, 12, 20),
      colors: [AppColors.header, AppColors.primaryDeep, AppColors.header],
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SkyBadge(size: 22),
              const SizedBox(width: 6),
              Expanded(
                child: TypewriterText(greeting, style: const TextStyle(color: Color(0xFFB8C6CF), fontSize: 15)),
              ),
              IconButton(
                tooltip: tr('Search'),
                color: Colors.white,
                icon: const Icon(Icons.search),
                onPressed: () => context.push('/search'),
              ),
              IconButton(
                tooltip: tr('Settings'),
                color: Colors.white,
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => context.push('/settings'),
              ),
            ],
          ),
          FadeSlideIn(
            offset: 14,
            child: Text(name,
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.1)),
          ),
          const SizedBox(height: 4),
          const PulseLine(),
          const SizedBox(height: 4),
          FutureBuilder<List<Dose>>(
            future: doses,
            builder: (context, snap) {
              final list = snap.data ?? const <Dose>[];
              final left = list.where((d) => d.status == 'due' || d.status == 'upcoming').length;
              final missed = list.where((d) => d.status == 'missed').length;
              final text = !snap.hasData
                  ? 'Loading today…'
                  : list.isEmpty
                      ? 'No medicines scheduled today'
                      : missed > 0
                          ? '$missed missed · $left still to take today'
                          : left == 0
                              ? 'All of today\'s medicines are done'
                              : '$left medicine dose${left == 1 ? '' : 's'} left today';
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push('/feature/36'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(22),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(missed > 0 ? Icons.error_outline : Icons.medication,
                          size: 18, color: missed > 0 ? const Color(0xFFFCA5A5) : AppColors.accent),
                      const SizedBox(width: 8),
                      Flexible(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13))),
                      if (list.isNotEmpty) _NextDoseCountdown(doses: list),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SosStrip extends StatelessWidget {
  const _SosStrip();

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      color: const Color(0xFFFFF6F6),
      onTap: () => context.push('/feature/12'),
      child: Row(
        children: [
          PulseRing(
            color: AppColors.critical,
            child: CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.critical,
              child: Text(tr('SOS'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Need help now?'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(tr('Emergency numbers and your contacts'), style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppColors.critical),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.icon, this.label, this.feature, this.color, this.tint);

  final IconData icon;
  final String label;
  final int feature;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.9,
      onTap: () => context.push('/feature/$feature'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: FloatingIcon(distance: 2.5, seconds: 2 + feature % 3, child: Icon(icon, color: color, size: 26)),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 32, // same height for one- and two-line labels keeps icons aligned
              child: Text(tr(label),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.25, color: AppColors.text)),
            ),
          ],
        ),
      ),
    );
  }
}


class _BannerCard extends StatelessWidget {
  const _BannerCard(
      {required this.icon, required this.title, required this.subtitle, required this.onTap, this.dark = false});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : AppColors.deep;
    return Pressable(
      scale: 0.98,
      child: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: dark ? AppColors.header : AppColors.mint,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: dark ? Colors.white12 : Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: dark ? Colors.white : AppColors.green),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: fg)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 12.5, color: dark ? Colors.white70 : AppColors.textMuted)),
                ]),
              ),
              Icon(Icons.chevron_right, color: fg),
            ]),
          ),
        ),
      ),
    ),
    );
  }
}


/// Shown while looking after a family member's profile.
class _FamilyBanner extends StatelessWidget {
  const _FamilyBanner();

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AuthProvider>().user?.firstName ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: AppColors.warning.withAlpha(30),
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          leading: Icon(Icons.diversity_3_rounded, color: AppColors.warning),
          title: Text("You are looking after $name's health",
              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
          subtitle: Text(tr('Medicines, reports and reminders here are theirs.')),
          trailing: TextButton(onPressed: () => context.push('/family'), child: Text(tr('Switch'))),
        ),
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  _MiniCard(this.icon, this.title, this.subtitle, this.route, {Color? color, Color? tint})
      : color = color ?? AppColors.accent,
        tint = tint ?? AppColors.accentTint;

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.96,
      child: Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push(route),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep, fontSize: 14)),
                Text(tr(subtitle),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              ]),
            ),
          ]),
        ),
      ),
    ),
    );
  }
}


/// "· next in 1 h 20 min" — counts down to the next dose; a ticking clock icon.
class _NextDoseCountdown extends StatefulWidget {
  const _NextDoseCountdown({required this.doses});
  final List<Dose> doses;

  @override
  State<_NextDoseCountdown> createState() => _NextDoseCountdownState();
}

class _NextDoseCountdownState extends State<_NextDoseCountdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Duration? next;
    for (final d in widget.doses.where((d) => d.status == 'upcoming')) {
      final p = d.time.split(':');
      final at = DateTime(now.year, now.month, now.day, int.parse(p[0]), int.parse(p[1]));
      final diff = at.difference(now);
      if (!diff.isNegative && (next == null || diff < next)) next = diff;
    }
    if (next == null) return const SizedBox.shrink();
    final h = next.inHours, m = next.inMinutes % 60;
    final label = h > 0 ? '$h h ${m.toString().padLeft(2, '0')} min' : '$m min';
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const _TickingClock(),
        const SizedBox(width: 4),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Text(label,
              key: ValueKey(label),
              style: const TextStyle(color: Color(0xFFFFC857), fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class _TickingClock extends StatefulWidget {
  const _TickingClock();

  @override
  State<_TickingClock> createState() => _TickingClockState();
}

class _TickingClockState extends State<_TickingClock> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: 16,
          height: 16,
          child: Stack(alignment: Alignment.center, children: [
            const Icon(Icons.circle_outlined, size: 16, color: Color(0xFFFFC857)),
            RotationTransition(
              turns: _c,
              child: Align(
                alignment: Alignment.center,
                child: Transform.translate(
                  offset: const Offset(0, -2.5),
                  child: Container(width: 1.6, height: 5, color: const Color(0xFFFFC857)),
                ),
              ),
            ),
          ]),
        ),
      );
}
