import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/theme_controller.dart';
import '../../services/app_lock.dart';
import '../../services/wake_word.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/lab_repository.dart';
import '../../widgets/server_address_dialog.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await showConfirmDialog(
      context,
      title: tr('Log out?'),
      message: tr('You will need to log in again to see your health data.'),
      confirmLabel: tr('Log out'),
      destructive: true,
    );
    if (ok) await auth.logout(); // the router returns to the login screen
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Settings'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: staggered([
          const SectionTitle('Account'),
          GroupedList(children: [
            ListRow(
              icon: Icons.email_outlined,
              title: tr('Email'),
              subtitle: user?.email ?? '',
              color: AppColors.primary,
              tint: AppColors.primaryTint,
              trailing: user == null || user.emailVerified
                  ? null
                  : Text(tr('Not verified'), style: TextStyle(color: AppColors.warning, fontSize: 12)),
            ),
            ListRow(
              icon: Icons.person_outline,
              title: tr('Edit profile'),
              color: AppColors.primary,
              tint: AppColors.primaryTint,
              onTap: () => context.go('/profile'),
            ),
          ]),
          const SectionTitle('Privacy'),
          GroupedList(children: [
            ListRow(
              icon: Icons.lock_outline,
              title: tr('Privacy & consent'),
              subtitle: tr('Choose what the app may use'),
              onTap: () => context.push('/settings/consent'),
            ),
            ListRow(
              icon: Icons.manage_history,
              title: tr('Account activity'),
              subtitle: tr('What happened in your account'),
              onTap: () => context.push('/feature/49'),
            ),
          ]),
          const SectionTitle('App'),
          GroupedList(children: [
            ListRow(
              icon: Icons.dns_outlined,
              title: tr('Server address'),
              subtitle: context.read<AuthProvider>().repository.api.baseUrl,
              onTap: () async {
                await showServerAddressDialog(context);
                if (context.mounted) (context as Element).markNeedsBuild();
              },
            ),
            ListRow(
              icon: Icons.language,
              title: tr('Language'),
              subtitle: tr('English · Urdu coming soon'),
              color: AppColors.mind,
              tint: AppColors.mindTint,
            ),
            ListRow(
              icon: Icons.notifications_outlined,
              title: tr('Notifications'),
              subtitle: tr('Medicine reminders and alerts'),
              color: AppColors.medicine,
              tint: AppColors.medicineTint,
            ),
          ]),
          SectionTitle(tr('Appearance')),
          const GroupedList(children: [_ThemeRow(), _LanguageRow()]),
          if (WakeWord.supported) ...[
            SectionTitle(tr('Voice')),
            const GroupedList(children: [_WakeWordRow()]),
          ],
          SectionTitle(tr('Security')),
          const GroupedList(children: [_AppLockRow()]),
          SectionTitle(tr('Lab prices')),
          const GroupedList(children: [_DemoPricesRow()]),
          const SizedBox(height: 24),
          GroupedList(children: [
            ListRow(
              icon: Icons.logout,
              title: tr('Log out'),
              color: AppColors.critical,
              tint: AppColors.criticalTint,
              trailing: const SizedBox.shrink(),
              onTap: () => _logout(context),
            ),
          ]),
          const SizedBox(height: 24),
          Center(
            child: Text('${AppConfig.appName} · version 0.1.0',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ),
        ]),
      ),
    );
  }
}


/// Switch for estimated (demo) lab prices for labs that do not publish prices. On by default.
class _DemoPricesRow extends StatefulWidget {
  const _DemoPricesRow();

  @override
  State<_DemoPricesRow> createState() => _DemoPricesRowState();
}

class _DemoPricesRowState extends State<_DemoPricesRow> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    DemoPrices.enabled().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListRow(
      icon: Icons.science_outlined,
      title: tr('Estimated lab prices'),
      subtitle: tr('Shows an approximate price for labs that have not published prices. Always marked "approx."'),
      color: const Color(0xFFC2410C),
      tint: const Color(0xFFFFEDD5),
      trailing: Switch(
        value: _on,
        onChanged: (v) {
          setState(() => _on = v);
          DemoPrices.set(v);
        },
      ),
    );
  }
}


/// Fingerprint / face lock switch (phones only).
class _AppLockRow extends StatefulWidget {
  const _AppLockRow();

  @override
  State<_AppLockRow> createState() => _AppLockRowState();
}

class _AppLockRowState extends State<_AppLockRow> {
  bool? _available;

  @override
  void initState() {
    super.initState();
    AppLock.instance.available().then((v) {
      if (mounted) setState(() => _available = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final can = _available == true;
    return ListRow(
      icon: Icons.fingerprint_rounded,
      title: tr('Fingerprint / face lock'),
      subtitle: can
          ? 'Ask for fingerprint, face or phone PIN when the app opens'
          : 'Available on a phone with a fingerprint, face or screen lock',
      color: AppColors.accent,
      tint: AppColors.accentTint,
      trailing: Switch(
        value: AppLock.instance.enabled,
        onChanged: !can
            ? null
            : (v) async {
                final ok = await AppLock.instance.setEnabled(v);
                if (!mounted) return;
                setState(() {});
                if (!ok) showMessage(context, 'Could not confirm. The lock was not turned on.', error: true);
              },
      ),
    );
  }
}


/// "Hey Health" hands-free voice assistant.
class _WakeWordRow extends StatefulWidget {
  const _WakeWordRow();

  @override
  State<_WakeWordRow> createState() => _WakeWordRowState();
}

class _WakeWordRowState extends State<_WakeWordRow> {
  @override
  void initState() {
    super.initState();
    WakeWord.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: WakeWord.instance.enabled,
      builder: (context, on, _) => ListRow(
        icon: Icons.record_voice_over_outlined,
        title: tr('"Hey Health" hands-free'),
        subtitle: tr('Say "Hey Health" on the home screen to ask without touching the phone. '
            'Works while the app is open; uses more battery.'),
        color: AppColors.accent,
        tint: AppColors.accentTint,
        trailing: Switch(
          value: on,
          onChanged: (v) async {
            final ok = await WakeWord.instance.setEnabled(v);
            if (!context.mounted) return;
            if (!ok) {
              showMessage(context, 'Allow the microphone for this app to use "Hey Health".', error: true);
            } else if (v) {
              showMessage(context, 'Go to the home screen and say "Hey Health".');
            }
          },
        ),
      ),
    );
  }
}

/// Light / dark / follow the phone.
class _ThemeRow extends StatelessWidget {
  const _ThemeRow();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AppColors.accentTint, borderRadius: BorderRadius.circular(11)),
              child: Center(child: SunMoon(dark: AppColors.dark)), // sun turns into a moon
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(tr('Theme'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text(tr('Light'))),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text(tr('Dark'))),
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.phone_android), label: Text(tr('Phone'))),
              ],
              selected: {ThemeController.instance.mode},
              onSelectionChanged: (s) => ThemeController.instance.set(s.first),
            ),
          ),
        ]),
      ),
    );
  }
}


/// App language for screens and buttons.
class _LanguageRow extends StatelessWidget {
  const _LanguageRow();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Lang.instance,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(icon: Icons.translate_rounded, size: 38),
            const SizedBox(width: 14),
            Expanded(child: Text(tr('Language'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'en', label: Text('English')),
                ButtonSegment(value: 'ur', label: Text('اردو')),
              ],
              selected: {Lang.instance.code},
              onSelectionChanged: (s) => Lang.instance.set(s.first),
            ),
          ),
        ]),
      ),
    );
  }
}
