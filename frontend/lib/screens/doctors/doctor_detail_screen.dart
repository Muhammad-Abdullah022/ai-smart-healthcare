import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../services/doctor_repository.dart';
import '../consult/doctor_panel_screens.dart';
import 'doctors_screens.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';
import '../../services/favorite_doctors.dart';

/// Doctor profile: a living green header with the doctor's photo (it shrinks into the top bar on scroll),
/// numbers that count up, one-tap Call / Directions / Copy, details and "Get Appointment".
class DoctorDetailScreen extends StatefulWidget {
  const DoctorDetailScreen(
      {super.key, required this.doctor, required this.repository, this.reason, this.fromChat = false});

  final Doctor doctor;
  final DoctorRepository repository;
  final String? reason;
  final bool fromChat;

  @override
  State<DoctorDetailScreen> createState() => _DoctorDetailScreenState();
}

class _DoctorDetailScreenState extends State<DoctorDetailScreen> {
  bool _aboutOpen = false;

  Doctor get d => widget.doctor;

  String get _about => d.about.isNotEmpty
      ? d.about
      : '${d.name} is a ${d.specialty.toLowerCase()} at ${d.clinic.isEmpty ? 'a hospital in ${d.city}' : d.clinic}. '
          'Listed in the Punjab Health Department consultants list. OPD timings and fees are set by the hospital.';

  Future<void> _call() async {
    final number = d.phone.split(',').first.trim();
    final ok = await launchUrl(Uri.parse('tel:${number.replaceAll(RegExp(r'[^0-9+]'), '')}'))
        .catchError((_) => false);
    if (ok || !mounted) return;
    _copy(number);
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied: $text')));
  }

  void _directions() {
    final q = [d.clinic, d.address, d.city].where((s) => s.isNotEmpty).join(', ');
    launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(q)}'),
            mode: LaunchMode.externalApplication)
        .catchError((_) => false);
  }

  Future<void> _book() async {
    if (d.online || d.hasAccount) {
      await showConsultRequestSheet(context, doctor: d, reason: widget.reason, fromChat: widget.fromChat);
      return;
    }
    final booked = await showDoctorBookingSheet(context,
        repository: widget.repository, doctor: d, reason: widget.reason, fromChat: widget.fromChat);
    // From the chat: go back to the chat (profile and list) after booking.
    if (booked && widget.fromChat && mounted) {
      Navigator.of(context)
        ..pop()
        ..pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(children: [
        Expanded(
          child: CustomScrollView(slivers: [
            SliverAppBar(
              pinned: true,
              stretch: true,
              expandedHeight: 330 + top * 0.2,
              backgroundColor: AppColors.header,
              foregroundColor: Colors.white,
              leading: Padding(
                padding: const EdgeInsets.all(6),
                child: _roundButton(
                  child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.deep),
                  onTap: () => Navigator.of(context).canPop() ? Navigator.pop(context) : context.go('/home'),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 6, 10, 6),
                  child: Material(
                    color: AppColors.card,
                    shape: const CircleBorder(),
                    child: ValueListenableBuilder<Set<String>>(
                      valueListenable: FavoriteDoctors.instance,
                      builder: (context, favs, _) => HeartToggle(
                        on: favs.contains(d.id),
                        offColor: AppColors.deep,
                        onChanged: (v) => FavoriteDoctors.instance.set(d.id, v),
                      ),
                    ),
                  ),
                ),
              ],
              // Collapsed: the name in the top bar.
              title: _CollapsedTitle(name: d.name),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                stretchModes: const [StretchMode.zoomBackground],
                background: _header(),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              sliver: SliverList(
                delegate: SliverChildListDelegate(staggered([
                  _stats(),
                  const SizedBox(height: 14),
                  _actions(),
                  const SizedBox(height: 14),
                  _detailsCard(),
                  const SizedBox(height: 14),
                  _aboutCard(),
                  if (d.sourceUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                        'Source: ${Uri.tryParse(d.sourceUrl)?.host ?? d.sourceUrl}'
                        '${d.checked.isNotEmpty ? ' · checked ${d.checked}' : ''}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  ],
                ])),
              ),
            ),
          ]),
        ),
        _bookButton(),
      ]),
    );
  }

  // ---------------------------------------------------------------- header
  Widget _header() {
    return LivingGradient(
      colors: [AppColors.header, AppColors.primaryDeep, AppColors.green],
      child: SafeArea(
        bottom: false,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          // Soft rings that breathe behind the photo.
          SizedBox(
            height: 170,
            child: Stack(alignment: Alignment.center, children: [
              for (final (i, size) in const [190.0, 150.0].indexed)
                _BreathingRing(size: size, delayMs: i * 600),
              Hero(tag: 'doctor-${d.id}', child: DoctorAvatar(doctor: d, size: 118)),
              // "Online now" dot at the photo's lower right edge, pulsing.
              if (d.online)
                Transform.translate(
                  offset: const Offset(42, 42),
                  child: PulseRing(
                    color: AppColors.softGreen,
                    size: 22,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                          color: AppColors.softGreen,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            offset: 12,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(d.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 4),
          FadeSlideIn(
            index: 1,
            offset: 12,
            child: Text(d.specialty,
                style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 14.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 10),
          FadeSlideIn(
            index: 2,
            offset: 12,
            child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
              if (d.online) _chip(Icons.circle, tr('Online now'), dot: true),
              if (!d.online && d.hasAccount) _chip(Icons.forum_outlined, tr('Chat with doctor')),
              if (d.government) _chip(Icons.account_balance_outlined, 'Govt. of Punjab'),
              if (d.city.isNotEmpty) _chip(Icons.location_on_outlined, d.city),
            ]),
          ),
          const SizedBox(height: 22),
        ]),
      ),
    );
  }

  Widget _chip(IconData icon, String text, {bool dot = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: dot ? 9 : 14, color: dot ? AppColors.softGreen : Colors.white),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _roundButton({required Widget child, required VoidCallback onTap, String? tooltip}) => Material(
        color: AppColors.card,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(message: tooltip ?? 'Back', child: Center(child: child)),
        ),
      );

  // ---------------------------------------------------------------- numbers
  Widget _stats() {
    return Row(children: [
      _stat(
        icon: Icons.work_history_outlined,
        color: AppColors.primary,
        value: d.experienceYears,
        suffix: d.experienceYears == null ? '' : ' yrs',
        fallback: tr('Consultant'),
        label: tr('Experience'),
      ),
      const SizedBox(width: 10),
      _stat(
        icon: Icons.payments_outlined,
        color: AppColors.success,
        value: d.fee?.round(),
        prefix: 'Rs ',
        fallback: d.government ? tr('Govt') : '—',
        label: d.fee != null ? tr('Fee') : tr('Hospital OPD'),
      ),
      const SizedBox(width: 10),
      _stat(
        icon: d.online ? Icons.videocam_outlined : Icons.local_hospital_outlined,
        color: AppColors.warning,
        fallback: d.online || d.hasAccount ? tr('Online') : tr('Clinic'),
        label: tr('Consultation'),
      ),
    ]);
  }

  Widget _stat({
    required IconData icon,
    required Color color,
    required String label,
    required String fallback,
    int? value,
    String prefix = '',
    String suffix = '',
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: AppColors.softShadow,
        ),
        child: Column(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withAlpha(30), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: value == null
                ? Text(fallback, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.deep))
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: value.toDouble()),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Text('$prefix${v.round()}$suffix',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.deep)),
                  ),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- quick actions
  Widget _actions() {
    final hasPhone = d.phone.isNotEmpty;
    final hasPlace = d.clinic.isNotEmpty || d.address.isNotEmpty;
    return Row(children: [
      _action(Icons.call_rounded, tr('Call'), AppColors.success, hasPhone ? _call : null),
      const SizedBox(width: 10),
      _action(Icons.directions_rounded, tr('Directions'), AppColors.primary, hasPlace ? _directions : null),
      const SizedBox(width: 10),
      _action(Icons.copy_rounded, tr('Copy number'), AppColors.warning,
          hasPhone ? () => _copy(d.phone.split(',').first.trim()) : null),
    ]);
  }

  Widget _action(IconData icon, String label, Color color, VoidCallback? onTap) {
    final off = onTap == null;
    return Expanded(
      child: Opacity(
        opacity: off ? 0.45 : 1,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: off ? AppColors.card : color.withAlpha(26),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: off ? AppColors.border : color.withAlpha(70)),
            ),
            child: Column(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.deep)),
            ]),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- details + about
  Widget _detailsCard() {
    final rows = <Widget>[
      if (d.qualification.isNotEmpty) _row(Icons.school_outlined, tr('Qualification'), d.qualification),
      if (d.clinic.isNotEmpty) _row(Icons.local_hospital_outlined, tr('Clinic / hospital'), d.clinic),
      if (d.address.isNotEmpty) _row(Icons.place_outlined, tr('Address'), d.address),
      if (d.timings.isNotEmpty) _row(Icons.schedule_rounded, tr('Timings'), d.timings),
      if (d.phone.isNotEmpty) _row(Icons.call_outlined, tr('Phone'), d.phone),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return _card(
      title: tr('Details'),
      icon: Icons.badge_outlined,
      child: Column(children: [for (final (i, r) in rows.indexed) FadeSlideIn(index: i, offset: 12, child: r)]),
    );
  }

  Widget _aboutCard() {
    final long = _about.length > 180;
    return _card(
      title: tr('About'),
      icon: Icons.info_outline_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Text(_about,
              maxLines: _aboutOpen || !long ? null : 4,
              overflow: _aboutOpen || !long ? TextOverflow.visible : TextOverflow.fade,
              style: TextStyle(color: AppColors.text, height: 1.5, fontSize: 13.5)),
        ),
        if (long)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            onPressed: () => setState(() => _aboutOpen = !_aboutOpen),
            child: Text(_aboutOpen ? tr('Show less') : tr('Read more')),
          ),
      ]),
    );
  }

  Widget _card({required String title, required IconData icon, required Widget child}) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: AppColors.softShadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.deep)),
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      );

  static Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: AppColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              SelectableText(value,
                  style: TextStyle(fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w500)),
            ]),
          ),
        ]),
      );

  // ---------------------------------------------------------------- book
  Widget _bookButton() {
    final label = d.online ? tr('Chat now') : d.hasAccount ? 'Book & chat with doctor' : 'Get Appointment';
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 12, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            child: BounceIn(
              child: Pressable(
                onTap: _book,
                child: Container(
                  height: 58,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: LinearGradient(colors: [AppColors.green, AppColors.header]),
                    boxShadow: [
                      BoxShadow(color: AppColors.green.withAlpha(80), blurRadius: 18, offset: const Offset(0, 8))
                    ],
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(d.online || d.hasAccount ? Icons.chat_rounded : Icons.event_available_rounded,
                        color: Colors.white),
                    const SizedBox(width: 10),
                    Text(label,
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
          if (d.online || d.hasAccount)
            TextButton(
              onPressed: () => showDoctorBookingSheet(context,
                  repository: widget.repository, doctor: d, reason: widget.reason, fromChat: widget.fromChat),
              child: Text(tr('Or request a clinic appointment')),
            )
          else
            const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

/// The doctor's name in the top bar, shown only once the big header has scrolled away.
class _CollapsedTitle extends StatelessWidget {
  const _CollapsedTitle({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    var t = 1.0;
    if (settings != null && settings.maxExtent > settings.minExtent) {
      t = ((settings.maxExtent - settings.currentExtent) / (settings.maxExtent - settings.minExtent)).clamp(0.0, 1.0);
    }
    return Opacity(
      opacity: ((t - 0.75) / 0.25).clamp(0.0, 1.0),
      child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
    );
  }
}

/// A soft white ring that slowly grows and fades behind the doctor's photo.
class _BreathingRing extends StatefulWidget {
  const _BreathingRing({required this.size, this.delayMs = 0});
  final double size;
  final int delayMs;

  @override
  State<_BreathingRing> createState() => _BreathingRingState();
}

class _BreathingRingState extends State<_BreathingRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void initState() {
    super.initState();
    _c.value = (widget.delayMs / 2600) % 1;
    _c.repeat(reverse: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = Curves.easeInOut.transform(_c.value);
          return Container(
            width: widget.size * (0.94 + 0.08 * t),
            height: widget.size * (0.94 + 0.08 * t),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withAlpha((18 + 22 * (1 - t)).round()),
            ),
          );
        },
      );
}
