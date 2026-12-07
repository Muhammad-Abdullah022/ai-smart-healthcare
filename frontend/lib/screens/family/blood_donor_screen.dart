import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/care_repository.dart';
import '../../services/lab_repository.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/state_views.dart';
import '../labs/lab_options_screen.dart' show CityPickerScreen;
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';
import '../../widgets/feature_page.dart';

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
const _blood = Color(0xFFC62828);
const _bloodTint = Color(0xFFFDECEC);

/// Blood donor finder: find donors by blood group + city, send a request, or become a donor.
class BloodDonorScreen extends StatefulWidget {
  const BloodDonorScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<BloodDonorScreen> createState() => _BloodDonorScreenState();
}

class _BloodDonorScreenState extends State<BloodDonorScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(tr('Blood donors')),
          bottom: TabBar(
            indicatorColor: _blood,
            labelColor: _blood,
            tabs: [Tab(text: tr('Find')), Tab(text: tr('Requests')), Tab(text: tr('Be a donor'))],
          ),
        ),
        body: const TabBarView(children: [_FindTab(), _RequestsTab(), _DonorTab()]),
      ),
    );
  }
}

Future<String?> _pickCity(BuildContext context, ApiClient api) => Navigator.of(context)
    .push<String>(MaterialPageRoute(builder: (_) => CityPickerScreen(repository: LabRepository(api))));

Widget _groupPicker(String? value, ValueChanged<String> onPick) => Wrap(spacing: 8, runSpacing: 8, children: [
      for (final g in bloodGroups)
        ChoiceChip(
          label: Text(g, style: const TextStyle(fontWeight: FontWeight.w800)),
          selected: value == g,
          showCheckmark: false,
          selectedColor: _blood,
          backgroundColor: _bloodTint,
          labelStyle: TextStyle(color: value == g ? Colors.white : _blood),
          side: BorderSide.none,
          onSelected: (_) => onPick(g),
        ),
    ]);

class _FindTab extends StatefulWidget {
  const _FindTab();
  @override
  State<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends State<_FindTab> {
  late final ApiClient _api = context.read<AuthProvider>().repository.api;
  late final CareRepository _repo = CareRepository(_api);
  String? _group;
  String? _city;
  Future<Map<String, dynamic>>? _future;

  @override
  void initState() {
    super.initState();
    LabRepository(_api).myCity().then((c) {
      if (mounted && c != null) setState(() => _city = c);
    }).catchError((_) {});
  }

  void _search() {
    if (_group == null || _city == null) {
      showMessage(context, 'Choose the blood group and city.', error: true);
      return;
    }
    setState(() => _future = _repo.searchDonors(_group!, _city!));
  }

  Future<void> _request() async {
    if (_group == null || _city == null) {
      showMessage(context, 'Choose the blood group and city first.', error: true);
      return;
    }
    final hospital = TextEditingController();
    final phone = TextEditingController();
    final when = TextEditingController();
    var units = 1;
    final sent = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Request $_group blood in $_city',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.deep)),
              const SizedBox(height: 4),
              Text(tr('Matching donors get a notification. Your phone is shown to them so they can call you.'),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              const SizedBox(height: 12),
              TextField(controller: hospital, decoration: InputDecoration(labelText: tr('Hospital'))),
              const SizedBox(height: 10),
              TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: tr('Contact phone'), hintText: '03xx-xxxxxxx')),
              const SizedBox(height: 10),
              TextField(controller: when, decoration: InputDecoration(labelText: tr('Needed by (e.g. today 6 pm)'))),
              const SizedBox(height: 10),
              Row(children: [
                Text(tr('Units (bags)')),
                const Spacer(),
                IconButton(
                    onPressed: units > 1 ? () => setS(() => units--) : null,
                    icon: const Icon(Icons.remove_circle_outline)),
                Text('$units', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                IconButton(
                    onPressed: units < 10 ? () => setS(() => units++) : null,
                    icon: const Icon(Icons.add_circle_outline)),
              ]),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _blood, minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.campaign_outlined),
                label: Text(tr('Send request')),
                onPressed: () async {
                  try {
                    final r = await _repo.requestBlood({
                      'blood_group': _group,
                      'city': _city,
                      'hospital': hospital.text.trim(),
                      'contact_phone': phone.text.trim(),
                      'needed_by': when.text.trim(),
                      'units': units,
                    });
                    if (ctx.mounted) Navigator.pop(ctx, (r['sent_to'] as num?)?.toInt() ?? 0);
                  } on ApiException catch (e) {
                    if (ctx.mounted) showMessage(ctx, e.message, error: true);
                  }
                },
              ),
            ]),
          ),
        ),
      ),
    );
    if (sent != null && mounted) {
      showMessage(context, sent == 0
          ? 'Request saved, but no matching donor is registered in $_city yet. Also call the hospital blood bank.'
          : 'Request sent to $sent donor${sent == 1 ? '' : 's'}. You will be notified when someone can donate.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      Text(tr('Patient needs blood group'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
      const SizedBox(height: 8),
      _groupPicker(_group, (g) => setState(() => _group = g)),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        icon: const Icon(Icons.location_on_outlined),
        label: Text(_city ?? 'Choose city'),
        onPressed: () async {
          final c = await _pickCity(context, _api);
          if (c != null) setState(() => _city = c);
        },
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size.fromHeight(50)),
            onPressed: _search,
            icon: const Icon(Icons.search),
            label: Text(tr('Find donors')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _blood, minimumSize: const Size.fromHeight(50)),
            onPressed: _request,
            icon: const Icon(Icons.campaign_outlined),
            label: Text(tr('Request')),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      if (_future != null)
        FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingView();
            if (snap.hasError) return Text('${snap.error}', style: TextStyle(color: AppColors.critical));
            final r = snap.data!;
            final donors = [for (final d in r['donors'] as List) (d as Map).cast<String, dynamic>()];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Can receive from: ${(r['compatible_groups'] as List).join(', ')}',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              const SizedBox(height: 8),
              if (donors.isEmpty)
                EmptyView(
                    icon: Icons.bloodtype_outlined,
                    title: tr('No donor found here yet'),
                    message: tr('Send a request anyway, and call the hospital blood bank or a blood donation society.'))
              else
                for (final d in donors)
                  FadeSlideIn(child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border)),
                    child: ListTile(
                      leading: CircleAvatar(
                          backgroundColor: _bloodTint,
                          child: Text('${d['blood_group']}',
                              style: const TextStyle(color: _blood, fontWeight: FontWeight.w800, fontSize: 13))),
                      title: Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(d['eligible'] == true
                          ? '${d['city']} · can donate now'
                          : '${d['city']} · donated in the last 3 months'),
                    ),
                  )),
              const SizedBox(height: 6),
              Text('${r['note']}', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]);
          },
        ),
    ]);
  }
}

class _RequestsTab extends StatefulWidget {
  const _RequestsTab();
  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> {
  late final CareRepository _repo = CareRepository(context.read<AuthProvider>().repository.api);
  late Future<List<Map<String, dynamic>>> _future = _repo.bloodRequests();

  void _reload() => setState(() => _future = _repo.bloodRequests());

  Future<void> _answer(String id, bool accept) async {
    if (accept &&
        !await showConfirmDialog(context,
            title: tr('Share your number?'),
            message: tr('The person who asked will see your name and phone number so they can call you.'),
            confirmLabel: tr('Yes, I can donate'))) {
      return;
    }
    try {
      await _repo.respond(id, accept);
      if (accept && mounted) celebrate(context, message: 'Thank you, hero! ❤');
      _reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) return ErrorView(message: tr('Could not load requests.'), onRetry: _reload);
        final list = snap.data!;
        if (list.isEmpty) {
          return EmptyView(
              icon: Icons.bloodtype_outlined,
              title: tr('No requests'),
              message: tr('Requests you send, and requests sent to you as a donor, appear here.'));
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: staggered([
            for (final r in list) _card(r),
          ])),
        );
      },
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final mine = r['mine'] == true;
    final open = r['status'] == 'open';
    final responses = [for (final x in r['responses'] as List? ?? const []) (x as Map).cast<String, dynamic>()];
    return FadeSlideIn(child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: AppColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: _bloodTint, borderRadius: BorderRadius.circular(10)),
            child: Text('${r['blood_group']}', style: const TextStyle(color: _blood, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(mine ? 'Your request · ${r['hospital']}' : '${r['requester_name']} · ${r['hospital']}',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
          ),
          if (!open) Text(tr('Closed'), style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        Text(
            '${r['city']} · ${r['units']} unit(s)${'${r['needed_by']}'.isNotEmpty ? ' · ${r['needed_by']}' : ''}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
        if (mine) ...[
          const SizedBox(height: 6),
          Text('Sent to ${r['sent_to']} donor(s) · ${responses.length} can donate',
              style: const TextStyle(fontSize: 12.5)),
          for (final x in responses)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.volunteer_activism, color: _blood),
              title: Text('${x['name']} (${x['blood_group']})'),
              subtitle: Text('${x['phone']}'),
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '${x['phone']}'));
                  showMessage(context, 'Number copied.');
                },
              ),
            ),
          if (open)
            TextButton(
              onPressed: () async {
                await _repo.closeRequest('${r['id']}');
                _reload();
              },
              child: Text(tr('Close request (blood arranged)')),
            ),
        ] else ...[
          const SizedBox(height: 4),
          Text('Contact: ${r['contact_phone']}', style: const TextStyle(fontSize: 12.5)),
          if (open)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: r['my_answer'] == null
                  ? Row(children: [
                      Expanded(
                        child: OutlinedButton(
                            onPressed: () => _answer('${r['id']}', false), child: Text(tr('Not now'))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: _blood),
                          onPressed: () => _answer('${r['id']}', true),
                          child: Text(tr('I can donate')),
                        ),
                      ),
                    ])
                  : Text(r['my_answer'] == true ? 'You said you can donate. Thank you!' : 'You said not now.',
                      style: TextStyle(color: AppColors.textMuted)),
            ),
        ],
      ]),
    ));
  }
}

class _DonorTab extends StatefulWidget {
  const _DonorTab();
  @override
  State<_DonorTab> createState() => _DonorTabState();
}

class _DonorTabState extends State<_DonorTab> {
  late final ApiClient _api = context.read<AuthProvider>().repository.api;
  late final CareRepository _repo = CareRepository(_api);
  final _phone = TextEditingController();
  String? _group;
  String? _city;
  bool _available = true;
  DateTime? _last;
  bool _registered = false;
  bool _loading = true;

  /// New donor: start with the city, phone and blood group already in the profile.
  Future<void> _prefillFromProfile() async {
    final auth = context.read<AuthProvider>().repository;
    try {
      final city = await LabRepository(_api).myCity();
      final p = await auth.getProfile();
      if (!mounted) return;
      setState(() {
        _city ??= city;
        if (_phone.text.isEmpty) _phone.text = p.phone ?? '';
        if (_group == null && p.bloodGroup != 'Unknown') _group = p.bloodGroup;
      });
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _repo.myDonor().then((d) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (d != null) {
          _registered = true;
          _group = d['blood_group'] as String?;
          _city = d['city'] as String?;
          _phone.text = d['phone'] as String? ?? '';
          _available = d['available'] as bool? ?? true;
          _last = DateTime.tryParse('${d['last_donated'] ?? ''}');
        }
      });
      if (d == null) _prefillFromProfile();
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_group == null || _city == null || _phone.text.trim().length < 10) {
      showMessage(context, 'Choose blood group, city and enter your phone number.', error: true);
      return;
    }
    try {
      await _repo.saveDonor({
        'blood_group': _group,
        'city': _city,
        'phone': _phone.text.trim(),
        'available': _available,
        if (_last != null)
          'last_donated': '${_last!.year}-${_last!.month.toString().padLeft(2, '0')}-${_last!.day.toString().padLeft(2, '0')}',
      });
      if (!mounted) return;
      setState(() => _registered = true);
      showMessage(context, 'Saved. Thank you for being a donor!');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: staggered([
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _bloodTint, borderRadius: BorderRadius.circular(16)),
        child: const Row(children: [
          DrippingDrop(child: Icon(Icons.bloodtype_rounded, color: _blood, size: 32)),
          SizedBox(width: 12),
          Expanded(
            child: Text(
                'One donation can save up to 3 lives. People near you only see your first name, blood group '
                'and city. Your number is shared only when you accept a request.',
                style: TextStyle(fontSize: 13, height: 1.4)),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      Text(tr('My blood group'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
      const SizedBox(height: 8),
      _groupPicker(_group, (g) => setState(() => _group = g)),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        icon: const Icon(Icons.location_on_outlined),
        label: Text(_city ?? 'My city'),
        onPressed: () async {
          final c = await _pickCity(context, _api);
          if (c != null) setState(() => _city = c);
        },
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: tr('Phone number'), prefixIcon: Icon(Icons.phone_outlined)),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        icon: const Icon(Icons.event_outlined),
        label: Text(_last == null ? 'Last donated (optional)' : 'Last donated ${_last!.day}/${_last!.month}/${_last!.year}'),
        onPressed: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
              context: context, initialDate: _last ?? now, firstDate: DateTime(now.year - 10), lastDate: now);
          if (d != null) setState(() => _last = d);
        },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _available,
        activeColor: _blood,
        onChanged: (v) => setState(() => _available = v),
        title: Text(tr('Available to donate')),
        subtitle: Text(tr('Turn off when you are ill, travelling or not able to donate')),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: _blood, minimumSize: const Size.fromHeight(52)),
        onPressed: _save,
        icon: const Icon(Icons.favorite_rounded),
        label: Text(_registered ? 'Save changes' : 'Register as a donor'),
      ),
      if (_registered)
        TextButton(
          onPressed: () async {
            await _repo.leaveDonors();
            if (mounted) {
              setState(() => _registered = false);
              showMessage(context, 'You are no longer listed as a donor.');
            }
          },
          child: Text(tr('Remove me from donors'), style: TextStyle(color: AppColors.critical)),
        ),
    ]));
  }
}
