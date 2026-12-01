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

  Future<void> _toggle(Child c, VaccineDose d) async {
    try {
      if (d.status == 'given') {
        await _repo.unmarkGiven(c.id, d.key);
      } else {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final first = c.dob.isAfter(today) ? today : c.dob;
        var initial = d.due.isAfter(today) ? today : d.due;
        if (initial.isBefore(first)) initial = first;
        final on = await showDatePicker(
            context: context,
            helpText: 'When was ${d.vaccine} given?',
            initialDate: initial,
            firstDate: first,
            lastDate: today);
        if (on == null) return;
        await _repo.markGiven(c.id, d.key, on);
        if (mounted) celebrate(context, message: '${d.vaccine} ✓');
      }
      _reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) showMessage(context, 'Could not save. Please try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Child vaccination'))),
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
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
            if (kids.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (var k = 0; k < kids.length; k++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8, bottom: 10),
                      child: ChoiceChip(
                        label: Text(kids[k].name, overflow: TextOverflow.ellipsis),
                        selected: k == i,
                        showCheckmark: false,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                            color: k == i ? Colors.white : AppColors.deep, fontWeight: FontWeight.w600),
                        onSelected: (_) => setState(() => _selected = k),
                      ),
                    ),
                ]),
              ),
            _header(c),
            const SizedBox(height: 14),
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                  Text(e.key, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.deep)),
                  Text('· ${_d(e.value.first.due)}', style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                ]),
              ),
              for (final (k, d) in e.value.indexed) FadeSlideIn(index: k, child: _doseTile(c, d)),
            ],
            const SizedBox(height: 8),
            Text('${c.source} Confirm dates with your EPI centre or Lady Health Worker.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.4)),
            TextButton.icon(
              onPressed: () async {
                if (await showConfirmDialog(context,
                    title: 'Remove ${c.name}?', message: tr('The vaccination record will be deleted.'),
                    confirmLabel: tr('Remove'), destructive: true)) {
                  try {
                    await _repo.deleteChild(c.id);
                    _selected = 0;
                    _reload();
                  } on ApiException catch (e) {
                    if (context.mounted) showMessage(context, e.message, error: true);
                  }
                }
              },
              icon: Icon(Icons.delete_outline, color: AppColors.critical, size: 18),
              label: Text(tr('Remove child'), style: TextStyle(color: AppColors.critical)),
            ),
          ]);
        },
      ),
    );
  }

  Widget _header(Child c) {
    final next = c.next;
    final now = DateTime.now();
    final ageDays = now.difference(c.dob).inDays.clamp(0, 100000);
    final age = ageDays < 60
        ? '$ageDays days'
        : ageDays < 730
            ? '${(ageDays / 30.4).floor()} months'
            : '${(ageDays / 365.25).floor()} years';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(children: [
        AnimatedRing(
          size: 72,
          stroke: 7,
          value: c.total == 0 ? 0 : c.given / c.total,
          color: AppColors.softGreen,
          track: Colors.white24,
          child: Text('${c.given}/${c.total}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
            Text('Age $age', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            const SizedBox(height: 6),
            if (c.overdue > 0)
              Text('${c.overdue} vaccine${c.overdue == 1 ? '' : 's'} overdue',
                  style: const TextStyle(color: Color(0xFFFFC9C9), fontWeight: FontWeight.w700))
            else if (next != null)
              Text('Next: ${next.vaccine} · ${_d(next.due)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13))
            else
              Text(tr('All routine vaccines done 🎉'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ]),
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
    return FadeSlideIn(child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: d.status == 'overdue' ? AppColors.critical.withAlpha(90) : AppColors.border),
      ),
      child: ListTile(
        onTap: () => _toggle(c, d),
        leading: Icon(icon, color: color),
        title: Text(d.vaccine, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
        subtitle: Text('${d.protects}\n$label', style: TextStyle(fontSize: 12, color: color, height: 1.35)),
        isThreeLine: true,
        trailing: d.status == 'given'
            ? Icon(Icons.undo_rounded, color: AppColors.textMuted, size: 20)
            : Text(tr('Mark given'), style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700, fontSize: 12.5)),
      ),
    ));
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
