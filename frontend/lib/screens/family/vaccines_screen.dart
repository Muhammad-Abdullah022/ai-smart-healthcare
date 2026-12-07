import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/care_repository.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/state_views.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';
import '../../widgets/feature_page.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _d(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Child vaccination (Pakistan EPI schedule): due dates from the date of birth, mark as given, reminders.
class VaccinesScreen extends StatefulWidget {
  const VaccinesScreen({super.key});

  @override
  State<VaccinesScreen> createState() => _VaccinesScreenState();
}

class _VaccinesScreenState extends State<VaccinesScreen> {
  late final CareRepository _repo = CareRepository(context.read<AuthProvider>().repository.api);
  late Future<List<Child>> _future = _repo.children();
  int _selected = 0;

  void _reload() => setState(() => _future = _repo.children());

  Future<void> _addChild() async {
    final added = await showModalBottomSheet<Child>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _AddChildSheet(repo: _repo),
    );
    if (added == null || !mounted) return;
    showMessage(context, '${added.name} added ✓');
    // Open the new child's schedule (the list is sorted youngest first).
    setState(() {
      _selectId = added.id;
      _future = _repo.children();
    });
  }

  String? _selectId;

  /// A vaccine counts only if given on (or at most 4 days before) its due date.
  static const _graceDays = 4;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The first day this dose may be marked as given.
  static DateTime _earliest(VaccineDose d) {
    final due = _dateOnly(d.due);
    return DateTime(due.year, due.month, due.day - _graceDays);
  }

  /// Too early: explain, and do not allow marking it.
  Future<void> _tooEarly(VaccineDose d) {
    final days = _earliest(d).difference(_today()).inDays;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.lock_clock_rounded, color: AppColors.warning, size: 40),
        title: Text('Too early for ${d.vaccine}'),
        content: Text('${d.vaccine} is given at ${d.age.toLowerCase()}, on ${_d(d.due)}. '
            'That is ${days + _graceDays} days from now, so it cannot be marked as given yet.\n\n'
            'If your child really got it early, please check with your EPI centre or Lady Health Worker.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('OK')))],
      ),
    );
  }

  Future<void> _toggle(Child c, VaccineDose d) async {
    final today = _today();
    if (d.status != 'given' && today.isBefore(_earliest(d))) {
      await _tooEarly(d);
      return;
    }
    var saved = false;
    try {
      if (d.status == 'given') {
        await _repo.unmarkGiven(c.id, d.key);
      } else {
        // Only dates from the due window (minus the grace days) up to today can be picked.
        final dob = _dateOnly(c.dob);
        var first = _earliest(d);
        if (first.isBefore(dob)) first = dob;
        if (first.isAfter(today)) first = today;
        var initial = _dateOnly(d.due);
        if (initial.isAfter(today)) initial = today;
        if (initial.isBefore(first)) initial = first;
        final on = await showDatePicker(
            context: context,
            helpText: 'When was ${d.vaccine} given?',
            initialDate: initial,
            firstDate: first,
            lastDate: today);
        if (on == null) return;
        await _repo.markGiven(c.id, d.key, on);
        saved = true;
      }
      _reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
      return;
    } catch (e) {
      // Show the real reason, so it can be fixed.
      if (mounted) showMessage(context, 'Could not save: $e', error: true);
      return;
    }
    // The celebration is only decoration: a problem there must never look like a failed save.
    if (saved && mounted) {
      try {
        celebrate(context, message: '${d.vaccine} ✓');
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const AppBackButton(), title: Text(tr('Child vaccination'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addChild,
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add child')),
      ),
      body: FutureBuilder<List<Child>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            final e = snap.error;
            return ErrorView(message: e is ApiException ? e.message : 'Could not load.', onRetry: _reload);
          }
          final kids = snap.data!;
          if (kids.isEmpty) {
            return EmptyView(
              icon: Icons.vaccines_outlined,
              title: tr('No child added'),
              message: 'Add your child with the date of birth to see every EPI vaccine and get a reminder '
                  'before each one.',
              actionLabel: tr('Add child'),
              onAction: _addChild,
            );
          }
          if (_selectId != null) {
            final at = kids.indexWhere((k) => k.id == _selectId);
            if (at >= 0) _selected = at;
            _selectId = null;
          }
          final i = _selected.clamp(0, kids.length - 1);
          final c = kids[i];
          final groups = <String, List<VaccineDose>>{};
          for (final d in c.doses) {
            groups.putIfAbsent(d.age, () => []).add(d);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 110), children: [
            _kidSwitcher(kids, i),
            const SizedBox(height: 10),
            FadeSlideIn(key: ValueKey('h-${c.id}'), child: _header(c)),
            const SizedBox(height: 18),
            for (final (gi, e) in groups.entries.indexed)
              FadeSlideIn(
                key: ValueKey('g-${c.id}-${e.key}'),
                index: gi,
                child: _group(c, e.key, e.value, last: gi == groups.length - 1),
              ),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline_rounded, size: 16, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text('${c.source} Confirm dates with your EPI centre or Lady Health Worker.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.4)),
              ),
            ]),
            const SizedBox(height: 14),
            Center(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.critical,
                  side: BorderSide(color: AppColors.critical.withAlpha(120)),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
                onPressed: _deleting ? null : () => _removeChild(c),
                icon: _deleting
                    ? SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.critical))
                    : const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text('${tr('Remove')} ${c.name}'),
              ),
            ),
          ]);
        },
      ),
    );
  }

  bool _deleting = false;

  /// Removes a child after asking. The child disappears at once; any error is shown, never hidden.
  Future<void> _removeChild(Child c) async {
    final ok = await showConfirmDialog(context,
        title: 'Remove ${c.name}?',
        message: tr('The vaccination record will be deleted.'),
        confirmLabel: tr('Remove'),
        destructive: true);
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    try {
      await _repo.deleteChild(c.id);
      if (!mounted) return;
      showMessage(context, '${c.name} removed');
      setState(() {
        _selected = 0;
        _future = _repo.children();
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (e) {
      if (mounted) showMessage(context, 'Could not remove ${c.name}. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  // ---------------------------------------------------------------- child chips
  Widget _kidSwitcher(List<Child> kids, int selected) {
    return SizedBox(
      height: 52,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (var k = 0; k < kids.length; k++)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Pressable(
              onTap: () => setState(() => _selected = k),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
                decoration: BoxDecoration(
                  gradient: k == selected ? LinearGradient(colors: [AppColors.green, AppColors.header]) : null,
                  color: k == selected ? null : AppColors.card,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: k == selected ? Colors.transparent : AppColors.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _kidAvatar(kids[k], 21, light: k == selected),
                  const SizedBox(width: 8),
                  Text(kids[k].name,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: k == selected ? Colors.white : AppColors.deep)),
                ]),
              ),
            ),
          ),
        Pressable(
          onTap: _addChild,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.green.withAlpha(70)),
            ),
            child: Row(children: [
              Icon(Icons.add_rounded, color: AppColors.green, size: 20),
              const SizedBox(width: 4),
              Text(tr('Add'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.green)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _kidAvatar(Child c, double r, {bool light = false}) {
    final girl = c.gender == 'female';
    final boy = c.gender == 'male';
    final bg = light
        ? Colors.white.withAlpha(50)
        : girl
            ? const Color(0xFFFCE7F3)
            : boy
                ? const Color(0xFFE0F2FE)
                : AppColors.mint;
    final fg = light
        ? Colors.white
        : girl
            ? const Color(0xFFDB2777)
            : boy
                ? const Color(0xFF0284C7)
                : AppColors.green;
    return CircleAvatar(
      radius: r,
      backgroundColor: bg,
      child: Icon(girl ? Icons.face_3_rounded : boy ? Icons.face_6_rounded : Icons.child_care_rounded,
          color: fg, size: r * 1.15),
    );
  }

  // ---------------------------------------------------------------- header
  Widget _header(Child c) {
    final next = c.next;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final ageDays = now.difference(c.dob).inDays.clamp(0, 100000);
    final age = ageDays < 60
        ? '$ageDays days'
        : ageDays < 730
            ? '${(ageDays / 30.4).floor()} months'
            : '${(ageDays / 365.25).floor()} years';
    final dueSoon = c.doses.where((d) => d.status == 'due').length;
    String? nextWhen;
    if (next != null) {
      final days = DateTime(next.due.year, next.due.month, next.due.day).difference(today).inDays;
      nextWhen = days == 0
          ? 'due today'
          : days > 0
              ? 'in $days day${days == 1 ? '' : 's'}'
              : next.status == 'overdue'
                  ? '${-days} day${days == -1 ? '' : 's'} late'
                  : 'due ${-days} day${days == -1 ? '' : 's'} ago';
    }
    return LivingGradient(
      colors: [AppColors.header, AppColors.primaryDeep, AppColors.green],
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.fromLTRB(16, 14, 6, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AnimatedRing(
            size: 76,
            stroke: 7,
            value: c.total == 0 ? 0 : c.given / c.total,
            color: AppColors.softGreen,
            track: Colors.white24,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedCount(
                  value: c.given,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
              Text('of ${c.total}', style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              Text('Age $age · born ${_d(c.dob)}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            ]),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            tooltip: tr('More'),
            onSelected: (v) {
              if (v == 'remove') _removeChild(c);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'remove',
                child: Row(children: [
                  Icon(Icons.delete_outline_rounded, color: AppColors.critical),
                  const SizedBox(width: 10),
                  Text(tr('Remove child'), style: TextStyle(color: AppColors.critical)),
                ]),
              ),
            ],
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          _pill(Icons.check_circle_rounded, '${c.given}', tr('Given'), const Color(0xFFB7F5C9)),
          const SizedBox(width: 6),
          _pill(Icons.alarm_rounded, '$dueSoon', tr('Due soon'), const Color(0xFFFDE68A)),
          const SizedBox(width: 6),
          _pill(Icons.error_outline_rounded, '${c.overdue}', tr('Overdue'), const Color(0xFFFFC9C9)),
          const SizedBox(width: 10),
        ]),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(14)),
            child: next == null
                ? Text(tr('All routine vaccines done 🎉'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))
                : Row(children: [
                    const Icon(Icons.vaccines_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Next: ${next.vaccine}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                    Text(nextWhen ?? '',
                        style: TextStyle(
                            color: nextWhen != null && nextWhen.endsWith('late') ? const Color(0xFFFFC9C9) : Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5)),
                  ]),
          ),
        ),
      ]),
    );
  }

  Widget _pill(IconData icon, String n, String label, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(n, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ),
          ]),
        ),
      );

  // ---------------------------------------------------------------- timeline
  (Color, IconData) _groupLook(List<VaccineDose> ds) {
    if (ds.every((d) => d.status == 'given')) return (AppColors.success, Icons.check_rounded);
    if (ds.any((d) => d.status == 'overdue')) return (AppColors.critical, Icons.priority_high_rounded);
    if (ds.any((d) => d.status == 'due')) return (AppColors.warning, Icons.alarm_rounded);
    return (AppColors.textMuted, Icons.schedule_rounded);
  }

  Widget _group(Child c, String age, List<VaccineDose> ds, {required bool last}) {
    final (color, icon) = _groupLook(ds);
    final given = ds.where((d) => d.status == 'given').length;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Timeline: a coloured dot for this age and a line to the next one.
        SizedBox(
          width: 34,
          child: Column(children: [
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: color.withAlpha(70), blurRadius: 8)],
              ),
              child: Icon(icon, size: 16, color: Colors.white),
            ),
            if (!last)
              Expanded(
                child: Container(
                  width: 2.5,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: given == ds.length ? AppColors.success.withAlpha(140) : AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color == AppColors.critical ? color.withAlpha(90) : AppColors.border),
              boxShadow: AppColors.softShadow,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(age, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: AppColors.deep)),
                      Text(_d(ds.first.due), style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ]),
                  ),
                  Text('$given/${ds.length}', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                ]),
              ),
              // Small progress bar for this age's vaccines.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: ds.isEmpty ? 0 : given / ds.length),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v,
                      minHeight: 5,
                      color: AppColors.success,
                      backgroundColor: AppColors.border.withAlpha(120),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              for (final (k, d) in ds.indexed) ...[
                if (k > 0) Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.border),
                _doseTile(c, d),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _doseTile(Child c, VaccineDose d) {
    final (Color color, IconData icon, String label) = switch (d.status) {
      'given' => (AppColors.success, Icons.check_circle_rounded, d.givenOn == null ? 'Given' : 'Given ${_d(d.givenOn!)}'),
      'overdue' => (AppColors.critical, Icons.error_outline_rounded, 'Overdue'),
      'due' => (AppColors.warning, Icons.alarm_rounded, 'Due now'),
      _ => (AppColors.textMuted, Icons.schedule_rounded, 'Upcoming'),
    };
    final given = d.status == 'given';
    return InkWell(
      onTap: () => _toggle(c, d),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
            child: Icon(icon, key: ValueKey(d.status), color: color, size: 26),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.vaccine,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.deep,
                      decoration: given ? TextDecoration.lineThrough : null,
                      decorationColor: AppColors.textMuted)),
              Text(d.protects, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: color.withAlpha(28), borderRadius: BorderRadius.circular(8)),
                child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
              ),
            ]),
          ),
          if (given)
            IconButton(
              tooltip: tr('Undo'),
              icon: Icon(Icons.undo_rounded, color: AppColors.textMuted, size: 20),
              onPressed: () => _toggle(c, d),
            )
          else if (_today().isBefore(_earliest(d)))
            // Not yet: cannot be marked before its time.
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                // The app theme makes buttons full width; here it must stay small or the
                // vaccine name gets squeezed into one letter per line.
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: AppColors.textMuted,
                side: BorderSide(color: AppColors.border),
              ),
              onPressed: () => _tooEarly(d),
              icon: const Icon(Icons.lock_clock_outlined, size: 16),
              label: Text('In ${_dateOnly(d.due).difference(_today()).inDays} days',
                  style: const TextStyle(fontSize: 12)),
            )
          else
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: color == AppColors.textMuted ? AppColors.mint : color.withAlpha(36),
                foregroundColor: color == AppColors.textMuted ? AppColors.green : color,
              ),
              onPressed: () => _toggle(c, d),
              child: Text(tr('Mark given'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    );
  }
}

/// "Add child" form. Scrolls above the keyboard on small phones, shows errors inside the sheet
/// (a snackbar would be hidden behind it) and cannot be sent twice.
class _AddChildSheet extends StatefulWidget {
  const _AddChildSheet({required this.repo});

  final CareRepository repo;

  @override
  State<_AddChildSheet> createState() => _AddChildSheetState();
}

class _AddChildSheetState extends State<_AddChildSheet> {
  final _name = TextEditingController();
  DateTime? _dob;
  String _gender = '';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      helpText: 'Date of birth',
      initialDate: _dob ?? today,
      firstDate: DateTime(today.year - 17, today.month, today.day),
      lastDate: today,
    );
    if (d != null && mounted) setState(() => _dob = d);
  }

  Future<void> _save() async {
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _error = "Please enter the child's name.");
      return;
    }
    if (_dob == null) {
      setState(() => _error = 'Please choose the date of birth.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final child = await widget.repo.addChild(name, _dob!, _gender);
      if (mounted) Navigator.pop(context, child);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not add the child. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Add child'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.deep)),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            enabled: !_saving,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _dob == null ? _pickDob() : _save(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: const InputDecoration(
                labelText: "Child's name", prefixIcon: Icon(Icons.child_care), counterText: ''),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'male', label: Text(tr('Boy'))),
              ButtonSegment(value: 'female', label: Text(tr('Girl'))),
            ],
            emptySelectionAllowed: true,
            selected: {if (_gender.isNotEmpty) _gender},
            onSelectionChanged: _saving ? null : (s) => setState(() => _gender = s.isEmpty ? '' : s.first),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.cake_outlined),
            label: Text(_dob == null ? 'Date of birth' : 'Born ${_d(_dob!)}'),
            onPressed: _saving ? null : _pickDob,
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: AppColors.critical.withAlpha(22), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(Icons.error_outline, color: AppColors.critical, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: TextStyle(color: AppColors.critical))),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size.fromHeight(52)),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(tr('Add child')),
          ),
        ]),
      ),
    );
  }
}
