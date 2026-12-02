import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_button.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

class _Page {
  const _Page(this.icon, this.title, this.body, this.orbit);
  final IconData icon;
  final String title;
  final String body;
  final List<IconData> orbit; // small icons circling the picture
}

const _pages = [
  _Page(Icons.medical_services_outlined, 'Understand your symptoms',
      'Describe how you feel and get clear, simple health information and next steps.',
      [Icons.thermostat_rounded, Icons.psychology_alt_rounded, Icons.biotech_rounded, Icons.forum_rounded]),
  _Page(Icons.medication_outlined, 'Manage medicines & records',
      'Keep prescriptions, reports and reminders together in one secure place.',
      [Icons.alarm_rounded, Icons.receipt_long_rounded, Icons.monitor_heart_rounded, Icons.vaccines_rounded]),
  _Page(Icons.health_and_safety_outlined, 'Your safety comes first',
      'This app does not replace a doctor. In an emergency, call 1122 or go to the nearest '
          'hospital immediately. Your health data stays private and under your control.',
      [Icons.lock_rounded, Icons.fingerprint_rounded, Icons.local_hospital_rounded, Icons.favorite_rounded]),
];

/// Three intro pages, shown only on the first launch.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      context.read<AuthProvider>().completeOnboarding();
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tints = [AppColors.accentTint, AppColors.medicineTint, AppColors.recordsTint];
    final strong = [AppColors.accent, AppColors.medicine, AppColors.records];
    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tints[_index].withValues(alpha: 0.9), AppColors.background],
          ),
        ),
        child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.read<AuthProvider>().completeOnboarding(),
                  child: Text(tr('Skip')),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final page = _pages[i];
                    // Parallax: text moves a little slower than the page while swiping.
                    return FadeSlideIn(child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        final pos = _controller.hasClients && _controller.position.haveDimensions
                            ? (_controller.page ?? 0) - i
                            : 0.0;
                        return Opacity(
                          opacity: (1 - pos.abs()).clamp(0.0, 1.0),
                          child: Transform.translate(offset: Offset(pos * 80, 0), child: child),
                        );
                      },
                      child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Orbit(
                          radius: 105,
                          center: Heartbeat(
                            amount: 0.05,
                            child: CircleAvatar(
                              radius: 72,
                              backgroundColor: AppColors.card,
                              child: Icon(page.icon, size: 72, color: strong[i]),
                            ),
                          ),
                          satellites: [
                            for (final ic in page.orbit) OrbitBadge(ic, color: strong[i], background: AppColors.card),
                          ],
                        ),
                        const SizedBox(height: 28),
                        Text(page.title,
                            textAlign: TextAlign.center,
                            style: textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700, color: AppColors.primary)),
                        const SizedBox(height: 16),
                        Text(page.body,
                            textAlign: TextAlign.center,
                            style: textTheme.bodyLarge?.copyWith(color: AppColors.textMuted, height: 1.5)),
                      ],
                    ),
                    ));
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _index ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index ? strong[_index] : AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              AppButton(label: _isLast ? 'Get started' : 'Next', onPressed: _next),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
