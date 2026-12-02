import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../services/api_client.dart';
import '../../services/consultation_repository.dart';
import '../../widgets/state_views.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

/// Doctor: the patient's health history (only when the patient has shared it in this consultation).
Future<void> showPatientHistory(BuildContext context, ConsultationRepository repo, String consultationId) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => _HistoryBody(future: repo.history(consultationId), scroll: scroll),
    ),
  );
}

class _HistoryBody extends StatelessWidget {
  const _HistoryBody({required this.future, required this.scroll});
  final Future<Map<String, dynamic>> future;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) {
          final e = snap.error;
          final notShared = e is ApiException && e.code == 'not_shared';
          return Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyView(
              icon: notShared ? Icons.lock_outline : Icons.error_outline,
              title: notShared ? 'History not shared' : 'Could not load history',
              message: e is ApiException ? e.message : '$e',
            ),
          );
        }
        final h = snap.data!;
        final p = (h['patient'] as Map?)?.cast<String, dynamic>() ?? {};
        List<Map<String, dynamic>> list(String k) =>
            [for (final x in h[k] as List? ?? const []) (x as Map).cast<String, dynamic>()];
        final vitals = (h['vitals'] as Map?)?.cast<String, dynamic>() ?? {};
        final adh = (h['adherence_30d'] as Map?)?.cast<String, dynamic>() ?? {};
        final current = list('current_medicines');
        final past = list('past_medicines');
        final rx = list('prescriptions');
        final reports = list('reports');
        final checks = list('symptom_checks');
        final consults = list('past_consultations');
        final hist = list('history');
        final mental = list('mental_health');
        final allergies = (p['allergies'] as List? ?? const []).join(', ');
        final conditions = (p['conditions'] as List? ?? const []).join(', ');
        final totalAdh = (adh['taken'] ?? 0) + (adh['skipped'] ?? 0) + (adh['missed'] ?? 0);

        return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: staggered([
          Text('${p['name'] ?? 'Patient'}',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.deep)),
          Text(
              [
                if (p['age'] != null) '${p['age']} years',
                if ('${p['gender'] ?? ''}'.isNotEmpty) '${p['gender']}',
                if ('${p['blood_group'] ?? ''}'.isNotEmpty && p['blood_group'] != 'Unknown') 'Blood ${p['blood_group']}',
                if ('${p['city'] ?? ''}'.isNotEmpty) '${p['city']}',
              ].join(' · '),
              style: TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 4),
          Text(tr('Shared by the patient for this consultation. Every view is logged.'),
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
          const SizedBox(height: 12),
          _box(
            color: allergies.isEmpty ? AppColors.primaryTint : AppColors.criticalTint,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Allergies: ${allergies.isEmpty ? 'none recorded' : allergies}',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: allergies.isEmpty ? AppColors.text : AppColors.critical)),
              const SizedBox(height: 2),
              Text('Conditions: ${conditions.isEmpty ? 'none recorded' : conditions}'),
            ]),
          ),
          if (vitals.isNotEmpty) ...[
            _title('Latest vitals', Icons.monitor_heart_outlined),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in vitals.values)
                _chip('${(v as Map)['label']}: ${_num(v['value'])}${v['value2'] != null ? '/${_num(v['value2'])}' : ''} ${v['unit']}'),
            ]),
          ],
          _title('Current medicines (${current.length})', Icons.medication_outlined),
          if (current.isEmpty) _muted('None recorded.'),
          for (final m in current)
            _line('${m['name']} ${m['strength'] ?? ''}'.trim(),
                [((m['times'] as List?) ?? const []).join(', '), '${m['instructions'] ?? ''}'].where((s) => s.isNotEmpty).join(' · ')),
          if (totalAdh > 0)
            _muted('Last 30 days: taken ${adh['taken']}, missed ${adh['missed']}, skipped ${adh['skipped']}'),
          if (rx.isNotEmpty) ...[
            _title('Past prescriptions', Icons.receipt_long_outlined),
            for (final r in rx)
              _line('${_date(r['date'])}${'${r['doctor'] ?? ''}'.isNotEmpty ? ' · ${r['doctor']}' : ''}',
                  ((r['medicines'] as List?) ?? const []).join('\n')),
          ],
          if (reports.isNotEmpty) ...[
            _title('Lab reports', Icons.biotech_outlined),
            for (final r in reports)
              _line(
                  '${_date(r['date'])} · ${r['type']}',
                  [
                    for (final a in (r['abnormal'] as List? ?? const []))
                      '${(a as Map)['name']}: ${a['value']} ${a['unit'] ?? ''} (${a['flag']})${a['critical'] == true ? ' ⚠' : ''}',
                  ].join('\n').ifBlank('${r['summary'] ?? 'No abnormal values'}'),
                  warn: (r['abnormal'] as List? ?? const []).isNotEmpty),
          ],
          if (checks.isNotEmpty) ...[
            _title('AI symptom checks', Icons.psychology_alt_outlined),
            for (final s in checks)
              _line('${_date(s['date'])} · ${s['urgency']}',
                  '${s['symptoms']}\nPossible: ${((s['possible_causes'] as List?) ?? const []).join(', ')}'),
          ],
          if (consults.isNotEmpty) ...[
            _title('Past online consultations', Icons.forum_outlined),
            for (final c in consults) _line('${_date(c['date'])} · ${c['doctor']} (${c['specialty']})', '${c['reason']}'),
          ],
          if (hist.isNotEmpty) ...[
            _title('Medical history', Icons.history_rounded),
            for (final x in hist) _line('${x['kind']}: ${x['name']}', '${x['year']} ${x['notes']}'.trim()),
          ],
          if (mental.isNotEmpty) ...[
            _title('Mental health screenings', Icons.self_improvement_outlined),
            for (final x in mental) _line('${_date(x['date'])} · ${x['test']}', 'Score ${x['score']} · ${x['severity']}'),
          ],
          if (past.isNotEmpty) ...[
            _title('Past medicines', Icons.inventory_2_outlined),
            for (final m in past) _line('${m['name']} ${m['strength'] ?? ''}'.trim(), '${m['start'] ?? ''} → ${m['end'] ?? ''}'),
          ],
        ]));
      },
    );
  }

  static String _num(dynamic v) {
    if (v is num) return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return '$v';
  }

  static String _date(dynamic v) {
    final d = DateTime.tryParse('$v');
    if (d == null) return '$v';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  static Widget _title(String t, IconData i) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Icon(i, size: 18, color: AppColors.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.deep))),
        ]),
      );

  static Widget _muted(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
      );

  static Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: AppColors.accentTint, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.deep)),
      );

  static Widget _box({required Widget child, required Color color}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: child,
      );

  static Widget _line(String title, String body, {bool warn = false}) => FadeSlideIn(child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: warn ? AppColors.warning.withAlpha(120) : AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
          if (body.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(body.trim(), style: TextStyle(fontSize: 12.5, color: AppColors.text, height: 1.35)),
          ],
        ]),
      ));
}

extension on String {
  String ifBlank(String other) => trim().isEmpty ? other : this;
}
