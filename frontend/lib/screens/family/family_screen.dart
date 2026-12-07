import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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

const relations = {
  'mother': 'Mother (Ammi)',
  'father': 'Father (Abbu)',
  'son': 'Son',
  'daughter': 'Daughter',
  'wife': 'Wife',
  'husband': 'Husband',
  'brother': 'Brother',
  'sister': 'Sister',
  'grandmother': 'Grandmother',
  'grandfather': 'Grandfather',
  'other': 'Other',
};

IconData relationIcon(String r) => switch (r) {
      'me' => Icons.person_rounded,
      'mother' || 'grandmother' || 'wife' || 'sister' => Icons.face_3_rounded,
      'son' || 'daughter' => Icons.child_care_rounded,
      _ => Icons.face_rounded,
    };

/// Family profiles: one login looks after Ammi, Abbu and the children — each with their own
/// medicines, reports and reminders.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  late final CareRepository _repo = CareRepository(context.read<AuthProvider>().repository.api);
  late Future<({List<FamilyMember> members, bool canManage})> _future = _repo.family();
  bool _switching = false;

  void _reload() => setState(() => _future = _repo.family());

  Future<void> _switch(FamilyMember m) async {
    setState(() => _switching = true);
    try {
      await context.read<AuthProvider>().switchProfile(m.id);
      if (!mounted) return;
      showMessage(context, m.isMain ? 'Back to your own profile.' : 'Now looking after ${m.name}.');
      context.go('/home');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _remove(FamilyMember m) async {
    final ok = await showConfirmDialog(context,
        title: 'Remove ${m.name}?',
        message: tr('They will be removed from your family list. Their health records are kept.'),
        confirmLabel: tr('Remove'),
        destructive: true);
    if (!ok) return;
    try {
      await _repo.removeMember(m.id);
      _reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _add() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddMemberSheet(repo: _repo),
    );
    if (added == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const AppBackButton(), title: Text(tr('Family profiles'))),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done || _switching) return const LoadingView();
          if (snap.hasError) {
            final e = snap.error;
            return ErrorView(message: e is ApiException ? e.message : 'Could not load family.', onRetry: _reload);
          }
          final data = snap.data!;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: staggered([
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Row(children: [
                Icon(Icons.diversity_3_rounded, color: Colors.white, size: 34),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                      'Look after the whole family from one phone. Each person has their own medicines, '
                      'reports and reminders. Their reminders also come to you.',
                      style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4)),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            for (final m in data.members) _tile(m, data.canManage),
            if (!data.canManage)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(tr('Switch back to the main account to add or remove family members.'),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              ),
          ]));
        },
      ),
      floatingActionButton: FutureBuilder(
        future: _future,
        builder: (context, snap) => snap.data?.canManage == true
            ? FloatingActionButton.extended(
                onPressed: _add,
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: Text(tr('Add family member')),
              )
            : const SizedBox.shrink(),
      ),
    );
  }

  Widget _tile(FamilyMember m, bool canManage) {
    final rel = m.isMain ? 'Main account (you)' : (relations[m.relation] ?? m.relation);
    final details = [
      rel,
      if (m.age != null) '${m.age} years',
      if (m.bloodGroup != 'Unknown') m.bloodGroup,
    ].join(' · ');
    return FadeSlideIn(child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: m.isCurrent ? AppColors.accent : AppColors.border, width: m.isCurrent ? 1.6 : 1),
        boxShadow: AppColors.softShadow,
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.accentTint,
          child: Icon(relationIcon(m.isMain ? 'me' : m.relation), color: AppColors.accent),
        ),
        title: Text(m.name, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.deep)),
        subtitle: Text(details, style: const TextStyle(fontSize: 12.5)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (m.isCurrent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: AppColors.accentTint, borderRadius: BorderRadius.circular(10)),
              child: Text(tr('Active'),
                  style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700, fontSize: 12)),
            )
          else
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.accent, visualDensity: VisualDensity.compact),
              onPressed: () => _switch(m),
              child: Text(tr('Switch')),
            ),
          if (canManage && !m.isMain)
            IconButton(
              tooltip: tr('Remove'),
              icon: Icon(Icons.more_vert, color: AppColors.textMuted),
              onPressed: () => _remove(m),
            ),
        ]),
      ),
    ));
  }
}

class _AddMemberSheet extends StatefulWidget {
  const _AddMemberSheet({required this.repo});
  final CareRepository repo;

  @override
  State<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends State<_AddMemberSheet> {
  final _name = TextEditingController();
  String _relation = 'mother';
  String _gender = '';
  String _blood = 'Unknown';
  DateTime? _dob;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showMessage(context, 'Please type the name.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.repo.addMember({
        'full_name': _name.text.trim(),
        'relation': _relation,
        'gender': _gender,
        'blood_group': _blood,
        if (_dob != null)
          'date_of_birth': '${_dob!.year}-${_dob!.month.toString().padLeft(2, '0')}-${_dob!.day.toString().padLeft(2, '0')}',
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Add family member'),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.deep)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Full name'), prefixIcon: Icon(Icons.badge_outlined)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _relation,
            decoration: InputDecoration(labelText: tr('Relation'), prefixIcon: Icon(Icons.family_restroom)),
            items: [for (final e in relations.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _relation = v ?? 'other'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _gender,
                decoration: InputDecoration(labelText: tr('Gender')),
                items: [
                  DropdownMenuItem(value: '', child: Text('—')),
                  DropdownMenuItem(value: 'female', child: Text(tr('Female'))),
                  DropdownMenuItem(value: 'male', child: Text(tr('Male'))),
                  DropdownMenuItem(value: 'other', child: Text(tr('Other'))),
                ],
                onChanged: (v) => setState(() => _gender = v ?? ''),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _blood,
                decoration: InputDecoration(labelText: tr('Blood group')),
                items: [
                  for (final g in const ['Unknown', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'])
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setState(() => _blood = v ?? 'Unknown'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.cake_outlined),
            label: Text(_dob == null
                ? 'Date of birth (optional)'
                : 'Born ${_dob!.day}/${_dob!.month}/${_dob!.year}'),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                  context: context,
                  initialDate: _dob ?? DateTime(now.year - 50),
                  firstDate: DateTime(1900),
                  lastDate: now);
              if (d != null) setState(() => _dob = d);
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size.fromHeight(52)),
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('Add')),
          ),
        ]),
      ),
    );
  }
}
