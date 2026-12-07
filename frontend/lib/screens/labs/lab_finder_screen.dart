import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/lab_repository.dart';
import '../../widgets/state_views.dart';
import 'lab_options_screen.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

/// Feature 6 — Nearby Laboratory Finder: the user's city, then every lab there with address and phone.
/// (Test prices are compared in feature 7, Lab Test Price Comparison.)
class LabFinderScreen extends StatefulWidget {
  const LabFinderScreen({super.key, this.repository});
  final LabRepository? repository;

  @override
  State<LabFinderScreen> createState() => _LabFinderScreenState();
}

class _LabFinderScreenState extends State<LabFinderScreen> {
  late final LabRepository _repo =
      widget.repository ?? LabRepository(context.read<AuthProvider>().repository.api);
  String? _city;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo.myCity().then((c) {
      if (!mounted) return;
      setState(() {
        _city = c;
        _loading = false;
      });
      if (c == null) _chooseCity();
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  Future<void> _chooseCity() async {
    final c = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => CityPickerScreen(repository: _repo, current: _city)));
    if (c == null || !mounted) return;
    setState(() => _city = c);
    _repo.saveCity(c).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_city != null) {
      return AllLabsScreen(key: ValueKey(_city), repository: _repo, city: _city!, onChangeCity: _chooseCity);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Nearby labs'))),
      body: _loading
          ? const LoadingView()
          : EmptyView(
              icon: Icons.location_city_outlined,
              title: tr('Choose your city'),
              message: tr('See every registered lab in your city with address and phone.'),
              actionLabel: tr('Choose city'),
              onAction: _chooseCity,
            ),
    );
  }
}

/// "Find a test & prices": choose the city and the test, then see every lab's price for it.
/// Used by Lab Test Price Comparison (feature 7) and by "Find a test" in the lab finder.
class TestPickerScreen extends StatefulWidget {
  const TestPickerScreen({super.key, this.repository, this.city});
  final LabRepository? repository;
  final String? city;

  @override
  State<TestPickerScreen> createState() => _TestPickerScreenState();
}

class _TestPickerScreenState extends State<TestPickerScreen> {
  late final LabRepository _repo =
      widget.repository ?? LabRepository(context.read<AuthProvider>().repository.api);
  String? _cityValue;
  Future<List<({String key, String name, int labsWithPrice})>>? _tests;
  String _q = '';
  final _search = TextEditingController();

  /// Tests people look for most, shown as one-tap chips.
  static const _popular = ['CBC', 'Sugar', 'HbA1c', 'Lipid', 'Liver', 'Kidney', 'Thyroid', 'Urine', 'Vitamin D', 'Dengue'];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(String word) {
    final next = _q.toLowerCase() == word.toLowerCase() ? '' : word;
    _search.text = next;
    setState(() => _q = next);
  }

  String get _city => _cityValue ?? '';

  @override
  void initState() {
    super.initState();
    if (widget.city != null) {
      _setCity(widget.city!);
    } else {
      _repo.myCity().then((c) {
        if (!mounted) return;
        if (c == null) {
          _chooseCity();
        } else {
          _setCity(c);
        }
      }).catchError((_) => _chooseCity());
    }
  }

  void _setCity(String c) => setState(() {
        _cityValue = c;
        _tests = _repo.tests(c);
      });

  Future<void> _chooseCity() async {
    final c = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => CityPickerScreen(repository: _repo, current: _cityValue)));
    if (c == null || !mounted) return;
    _repo.saveCity(c).catchError((_) {});
    _setCity(c);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Compare test prices')),
        actions: [
          TextButton.icon(
            onPressed: _chooseCity,
            icon: const Icon(Icons.location_on_outlined, size: 18),
            label: Text(_cityValue ?? 'Choose city'),
          ),
        ],
      ),
      body: _tests == null
          ? EmptyView(
              icon: Icons.location_city_outlined,
              title: tr('Choose your city'),
              message: tr('Then pick a test to see every lab\'s price.'),
              actionLabel: tr('Choose city'),
              onAction: _chooseCity,
            )
          : _testList(),
    );
  }

  Widget _testList() {
    return FutureBuilder<List<({String key, String name, int labsWithPrice})>>(
      future: _tests,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) {
          final e = snap.error;
          return ErrorView(
            message: e is ApiException ? e.message : 'Could not load tests.',
            onRetry: () => setState(() => _tests = _repo.tests(_city)),
          );
        }
        final q = _q.toLowerCase();
        final list = snap.data!.where((t) => q.isEmpty || t.name.toLowerCase().contains(q)).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: tr('Search a test, e.g. CBC, sugar, thyroid')),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Row(children: [
              for (final (i, w) in _popular.indexed)
                FadeSlideIn(
                  index: i,
                  offset: 10,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: Icon(Icons.biotech_outlined, size: 16, color: AppColors.accent),
                      label: Text(w),
                      selected: _q.toLowerCase() == w.toLowerCase(),
                      onSelected: (_) => _pick(w),
                    ),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyView(
                    icon: Icons.search_off_rounded,
                    title: tr('No test found'),
                    message: tr('Try another name, e.g. CBC, sugar or thyroid.'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final t = list[i];
                      final has = t.labsWithPrice > 0;
                      return FadeSlideIn(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Pressable(
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => LabOptionsScreen(tests: [t.name], city: _city, repository: _repo))),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: has ? AppColors.green.withAlpha(60) : AppColors.border),
                              ),
                              child: Row(children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                      color: has ? AppColors.mint : AppColors.background,
                                      borderRadius: BorderRadius.circular(12)),
                                  child: Icon(Icons.biotech_rounded,
                                      color: has ? AppColors.green : AppColors.textMuted, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(t.name,
                                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
                                    const SizedBox(height: 2),
                                    Text(
                                      has ? 'Compare prices in $_city' : 'No published price in $_city yet',
                                      style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                                    ),
                                  ]),
                                ),
                                if (has)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: AppColors.mint, borderRadius: BorderRadius.circular(20)),
                                    child: Text('${t.labsWithPrice} lab${t.labsWithPrice == 1 ? '' : 's'}',
                                        style: TextStyle(
                                            fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.success)),
                                  ),
                                Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                              ]),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}
