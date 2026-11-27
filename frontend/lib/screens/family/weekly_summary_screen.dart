import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/care_repository.dart';
import '../../widgets/state_views.dart';
import '../../core/i18n/lang.dart';

/// "Your week in health" — the same summary that arrives as a notification every Sunday.
class WeeklySummaryScreen extends StatefulWidget {
  const WeeklySummaryScreen({super.key});

  @override
  State<WeeklySummaryScreen> createState() => _WeeklySummaryScreenState();
}

class _WeeklySummaryScreenState extends State<WeeklySummaryScreen> {
  late Future<Map<String, dynamic>> _future =
      CareRepository(context.read<AuthProvider>().repository.api).weeklySummary();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Your week in health'))),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(
                message: tr('Could not load the summary.'),
                onRetry: () => setState(() =>
                    _future = CareRepository(context.read<AuthProvider>().repository.api).weeklySummary()));
          }
          final s = snap.data!;
          final lines = [for (final l in s['lines'] as List? ?? const []) '$l'];
          final med = (s['medicines'] as Map?)?.cast<String, dynamic>() ?? {};
          final pct = (med['percent_taken'] as num?)?.toInt();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: Stack(alignment: Alignment.center, children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: pct == null ? 0 : pct / 100,
                        strokeWidth: 8,
                        backgroundColor: Colors.white24,
                        valueColor: AlwaysStoppedAnimation(AppColors.softGreen),
                      ),
                    ),
                    Text(pct == null ? '–' : '$pct%',
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${s['from']} → ${s['to']}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Text(pct == null ? 'No medicine doses logged' : 'Medicines taken on time',
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            if (lines.isEmpty)
              EmptyView(
                  icon: Icons.insights_outlined,
                  title: tr('Nothing logged this week'),
                  message: tr('Mark your medicines, add BP / sugar readings and log your mood to see your summary.'))
            else
              for (final l in lines)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border)),
                  child: Row(children: [
                    Icon(_icon(l), color: _color(l)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(l, style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.deep))),
                  ]),
                ),
            const SizedBox(height: 8),
            Text('Every Sunday this summary also comes as a notification. Health information only — '
                'talk to your doctor about high readings.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]);
        },
      ),
    );
  }

  static IconData _icon(String l) => l.startsWith('Medicines')
      ? Icons.medication_rounded
      : l.startsWith('BP')
          ? Icons.monitor_heart_outlined
          : l.contains('sugar') || l.startsWith('Sugar') || l.startsWith('Fasting')
              ? Icons.water_drop_outlined
              : l.startsWith('Weight')
                  ? Icons.monitor_weight_outlined
                  : Icons.mood_rounded;

  static Color _color(String l) => l.contains('(high)')
      ? AppColors.critical
      : l.contains('a little high') || l.contains('borderline')
          ? AppColors.warning
          : AppColors.accent;
}
