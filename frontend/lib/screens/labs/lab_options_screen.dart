import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/lab_repository.dart';
import '../../widgets/state_views.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

/// After a symptom check: each suggested test in English, and labs in the user's city
/// with their published prices (cheapest first). Only sourced data, with source and date.
class LabOptionsScreen extends StatefulWidget {
  const LabOptionsScreen({super.key, required this.tests, this.repository, this.city});

  final List<String> tests;

  /// Show this city instead of the one saved in the profile.
  final String? city;
  final LabRepository? repository;

  @override
  State<LabOptionsScreen> createState() => _LabOptionsScreenState();
}

class _LabOptionsScreenState extends State<LabOptionsScreen> {
  late final LabRepository _repo =
      widget.repository ?? LabRepository(context.read<AuthProvider>().repository.api);
  String? _city;
  Future<LabOptions>? _future;
  bool _loadingCity = true;
  String? _error;

  /// How each test's labs are ordered.
  _Sort _sort = _Sort.cheapest;

  @override
  void initState() {
    super.initState();
    _loadCity();
  }

  Future<void> _loadCity() async {
    if (widget.city != null) {
      setState(() {
        _loadingCity = false;
        _city = widget.city;
        _future = _repo.options(widget.city!, widget.tests);
      });
      return;
    }
    try {
      final c = await _repo.myCity();
      if (!mounted) return;
      setState(() {
        _loadingCity = false;
        _city = c;
        if (c != null) _future = _repo.options(c, widget.tests);
      });
      if (c == null) await _pickCity();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loadingCity = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _pickCity() async {
    final chosen = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => CityPickerScreen(repository: _repo, current: _city)));
    if (chosen == null || !mounted) return;
    setState(() {
      _city = chosen;
      _future = _repo.options(chosen, widget.tests);
    });
    try {
      await _repo.saveCity(chosen);
    } catch (_) {}
  }

  String _rs(double p) => p == 0 ? 'Free*' : 'Rs ${p.toStringAsFixed(p.truncateToDouble() == p ? 0 : 2)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tests.length == 1 ? 'Labs & prices' : 'Tests & labs'),
        actions: [
          if (_city != null)
            TextButton.icon(
              onPressed: _pickCity,
              icon: const Icon(Icons.location_on_outlined, size: 18),
              label: Text(_city!),
            ),
        ],
      ),
      body: _loadingCity
          ? const LoadingView()
          : _error != null
              ? ErrorView(message: _error!, onRetry: () {
                  setState(() {
                    _error = null;
                    _loadingCity = true;
                  });
                  _loadCity();
                })
              : _future == null
                  ? EmptyView(
                      icon: Icons.location_city_outlined,
                      title: tr('Choose your city'),
                      message: tr('We show labs and prices for your city.'),
                      actionLabel: tr('Choose city'),
                      onAction: _pickCity,
                    )
                  : FutureBuilder<LabOptions>(
                      future: _future,
                      builder: (context, snap) {
                        if (snap.connectionState != ConnectionState.done) return const LoadingView();
                        if (snap.hasError) {
                          final e = snap.error;
                          return ErrorView(
                            message: e is ApiException ? e.message : 'Could not load labs.',
                            onRetry: () => setState(() => _future = _repo.options(_city!, widget.tests)),
                          );
                        }
                        return _body(snap.data!);
                      },
                    ),
    );
  }

  Widget _body(LabOptions o) {
    final comparable = o.tests.any((t) => t.offers.where((x) => x.price != null).length > 1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: staggered([
        if (comparable)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<_Sort>(
              segments: [
                ButtonSegment(
                    value: _Sort.cheapest, icon: const Icon(Icons.trending_down_rounded), label: _segLabel(tr('Cheapest'))),
                ButtonSegment(value: _Sort.real, icon: const Icon(Icons.verified_outlined), label: _segLabel(tr('Real price'))),
                ButtonSegment(value: _Sort.name, icon: const Icon(Icons.sort_by_alpha_rounded), label: _segLabel(tr('A–Z'))),
              ],
              selected: {_sort},
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              onSelectionChanged: (s) => setState(() => _sort = s.first),
            ),
          ),
        for (final t in o.tests) _TestCard(test: t, city: o.city, rs: _rs, sort: _sort),
        if (o.otherLabs.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('More labs in ${o.city}',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.primary)),
          const SizedBox(height: 2),
          Text(tr('These labs have not published a price — call to ask.'),
              style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border)),
            child: Column(children: [
              for (var i = 0; i < o.otherLabs.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                _LabRow(offer: o.otherLabs[i], priceText: 'Ask price'),
              ],
            ]),
          ),
          const SizedBox(height: 10),
          if (o.otherTotal > o.otherLabs.length)
            OutlinedButton.icon(
              icon: const Icon(Icons.list_alt_outlined),
              label: Text('See all ${o.otherTotal} labs in ${o.city}'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => AllLabsScreen(repository: _repo, city: o.city))),
            ),
        ],
        if (o.tests.every((t) => t.offers.isEmpty) && o.otherLabs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'We have no verified labs for ${o.city} yet. You can find registered labs in the '
              'Punjab Healthcare Commission directory: ${o.directoryUrl}',
              style: const TextStyle(height: 1.4),
            ),
          ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, size: 16, color: AppColors.textMuted),
          SizedBox(width: 6),
          Expanded(
            child: Text('Prices come from each lab\'s own published list and can change. '
                'Please confirm with the lab before you go. Tap "Details" to see the source.',
                style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textMuted)),
          ),
        ]),
      ]),
    );
  }
}

bool _isGov(LabOffer o) {
  final t = o.labType.toLowerCase();
  return t.contains('govern') || t.contains('public') || t.contains('institutional');
}

bool _isPrivate(LabOffer o) => !_isGov(o) && o.labType.toLowerCase().contains('private');

/// Cheapest: lowest price first (a real price before an estimate at the same price).
/// Real price: labs that published their price first, then estimates, then "ask price".
/// A–Z: by lab name.
enum _Sort { cheapest, real, name }

List<LabOffer> _sorted(List<LabOffer> offers, _Sort sort) {
  int price(LabOffer o, LabOffer p) {
    final a = o.price, b = p.price;
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  int nameOf(LabOffer a, LabOffer b) => a.lab.toLowerCase().compareTo(b.lab.toLowerCase());
  int kind(LabOffer o) => o.price == null ? 2 : (o.demo ? 1 : 0); // 0 real, 1 estimate, 2 ask

  final list = [...offers];
  // Every comparison ends with the lab name, so the order is always the same (no random swaps).
  list.sort(switch (sort) {
    _Sort.cheapest => (a, b) {
        final c = price(a, b);
        if (c != 0) return c;
        final k = kind(a).compareTo(kind(b));
        return k != 0 ? k : nameOf(a, b);
      },
    _Sort.real => (a, b) {
        final k = kind(a).compareTo(kind(b));
        if (k != 0) return k;
        final c = price(a, b);
        return c != 0 ? c : nameOf(a, b);
      },
    _Sort.name => nameOf,
  });
  return list;
}

class _TestCard extends StatelessWidget {
  const _TestCard({required this.test, required this.city, required this.rs, this.sort = _Sort.cheapest});
  final TestLabs test;
  final String city;
  final String Function(double) rs;
  final _Sort sort;

  @override
  Widget build(BuildContext context) {
    final priced = test.offers.where((o) => o.price != null && !o.demo).toList();
    final demoCount = test.offers.where((o) => o.demo).length;
    final cheapest = priced.isEmpty ? null : priced.first.price;
    // Price range of every offer with a price (real or estimated), for the comparison bars.
    final prices = [for (final o in test.offers) if (o.price != null) o.price!];
    final lo = prices.isEmpty ? 0.0 : prices.reduce((a, b) => a < b ? a : b);
    final hi = prices.isEmpty ? 0.0 : prices.reduce((a, b) => a > b ? a : b);
    final offers = _sorted(test.offers, sort);
    return FadeSlideIn(child: Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: const [BoxShadow(color: Color(0x0A1B4332), blurRadius: 14, offset: Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [AppColors.diagnosisTint, AppColors.card]),
          ),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.biotech_outlined, color: AppColors.diagnosis, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(test.nameEn,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.primary)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (cheapest != null) '${priced.length} real price${priced.length == 1 ? '' : 's'} · from ${rs(cheapest)}',
                    if (cheapest == null && demoCount == 0) 'No published price in $city yet',
                    if (demoCount > 0) '$demoCount estimated price${demoCount == 1 ? '' : 's'}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                ),
              ]),
            ),
          ]),
        ),
        // Lowest / highest / how much you can save, counting up.
        if (prices.length > 1 && hi > lo)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(children: [
              _Stat(label: tr('Lowest'), value: lo, color: AppColors.success, rs: rs),
              const SizedBox(width: 8),
              _Stat(label: tr('Highest'), value: hi, color: AppColors.critical, rs: rs),
              const SizedBox(width: 8),
              _Stat(label: tr('You can save'), value: hi - lo, color: AppColors.primary, rs: rs),
            ]),
          ),
        if (test.offers.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Text(tr('Ask the labs listed below for this test\'s price.'),
                style: TextStyle(color: AppColors.textMuted)),
          )
        else
          for (var i = 0; i < offers.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
            FadeSlideIn(
              key: ValueKey('${sort.name}-${offers[i].lab}-${offers[i].branch}-$i'),
              index: i,
              child: _LabRow(
                offer: offers[i],
                priceText: offers[i].price == null ? 'Ask price' : rs(offers[i].price!),
                showTestName: true,
                best: priced.length > 1 && !offers[i].demo && offers[i].price == cheapest,
                range: prices.length > 1 && hi > lo ? (lo, hi) : null,
              ),
            ),
          ],
      ]),
    ));
  }
}

/// One lab: name and price first, then area and phone; source and notes behind "Details".
class _LabRow extends StatelessWidget {
  const _LabRow(
      {required this.offer, required this.priceText, this.showTestName = false, this.best = false, this.range});
  final LabOffer offer;
  final String priceText;
  final bool showTestName;
  final bool best;

  /// (lowest, highest) price of this test: draws a bar showing where this lab's price sits.
  final (double, double)? range;

  static String _cleanAddress(String a) => a
      .replaceAll(' (one of the branches)', '')
      .replaceAll(RegExp(r'\s*\((street )?address not (listed|stated) in source\)'), '')
      .trim();

  /// Opens the phone's dialer; where there is none (web / PC) the number is copied instead.
  Future<void> _call(BuildContext context) async {
    final first = offer.phone.split(',').first.trim();
    final ok = await launchUrl(Uri.parse('tel:${first.replaceAll(RegExp(r'[^0-9+]'), '')}')).catchError((_) => false);
    if (ok || !context.mounted) return;
    Clipboard.setData(ClipboardData(text: first));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Number copied: $first')));
  }

  /// Google Maps search for the lab (name, branch and area).
  void _directions() {
    final q = [offer.lab, offer.branch, _cleanAddress(offer.address)].where((s) => s.isNotEmpty).join(', ');
    launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(q)}'),
            mode: LaunchMode.externalApplication)
        .catchError((_) => false);
  }

  void _details(BuildContext context) {
    final o = offer;
    final gov = _isGov(o);
    final area = _cleanAddress(o.address);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: staggered([
          // Lab card: initial, name, branch, price.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: Colors.white.withAlpha(40),
                child: Text(o.lab.trim().isEmpty ? '?' : o.lab.trim()[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.lab,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  if (o.branch.isNotEmpty)
                    Text(o.branch, style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    if (gov) _darkTag(Icons.account_balance_outlined, 'Government'),
                    if (o.branches > 1) _darkTag(Icons.store_mall_directory_outlined, '${o.branches} branches'),
                    if (o.labType.isNotEmpty && !gov) _darkTag(Icons.verified_outlined, o.labType.split('(').first.trim()),
                  ]),
                ]),
              ),
              if (o.price != null)
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(priceText.isEmpty ? 'Rs ${o.price!.toStringAsFixed(0)}' : priceText,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  Text(o.demo ? tr('approx.') : tr('published'),
                      style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11)),
                ]),
            ]),
          ),
          const SizedBox(height: 12),
          // One-tap actions.
          Row(children: [
            if (o.phone.isNotEmpty && !o.phoneDemo) ...[
              _bigAction(Icons.call_rounded, tr('Call'), AppColors.success, () => _call(context)),
              const SizedBox(width: 8),
            ],
            _bigAction(Icons.directions_rounded, tr('Directions'), AppColors.primary, _directions),
            if (o.phone.isNotEmpty && !o.phoneDemo) ...[
              const SizedBox(width: 8),
              _bigAction(Icons.copy_rounded, tr('Copy number'), AppColors.warning, () {
                final first = o.phone.split(',').first.trim();
                Clipboard.setData(ClipboardData(text: first));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Number copied: $first')));
              }),
            ],
          ]),
          const SizedBox(height: 12),
          // Facts, each with an icon.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            decoration: BoxDecoration(
                color: AppColors.card, borderRadius: BorderRadius.circular(20), boxShadow: AppColors.softShadow),
            child: Column(children: [
              if (o.publishedName.isNotEmpty) _fact(Icons.biotech_outlined, tr('Lab calls this test'), o.publishedName),
              if (area.isNotEmpty && !o.addressDemo) _fact(Icons.place_outlined, tr('Address'), area),
              if (o.phone.isNotEmpty && !o.phoneDemo) _fact(Icons.call_outlined, tr('Phone'), o.phone),
              if (o.discountPrice != null)
                _fact(Icons.local_offer_outlined, tr('Online price'), 'Rs ${o.discountPrice!.toStringAsFixed(0)}'),
              if (o.sourceUrl.isNotEmpty)
                _fact(Icons.link_rounded, tr('Source'),
                    '${Uri.tryParse(o.sourceUrl)?.host ?? o.sourceUrl}${o.checked.isEmpty ? '' : ' · checked ${o.checked}'}'),
            ]),
          ),
          if (o.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: o.demo ? AppColors.warningTint : AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(14)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(o.demo ? Icons.info_outline_rounded : Icons.sticky_note_2_outlined,
                    size: 18, color: o.demo ? AppColors.warning : AppColors.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(o.notes, style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.text))),
              ]),
            ),
          ],
          const SizedBox(height: 10),
          Text(tr('Prices can change — please confirm with the lab before you go.'),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ])),
      ),
    );
  }

  static Widget _darkTag(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
      );

  static Widget _bigAction(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: color.withAlpha(26),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withAlpha(70)),
            ),
            child: Column(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.deep)),
            ]),
          ),
        ),
      );

  static Widget _fact(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: AppColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              SelectableText(value, style: TextStyle(fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w500)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final gov = o.labType.toLowerCase().contains('govern') || o.labType.toLowerCase().contains('public');
    final area = _cleanAddress(o.address);
    final initials = o.lab.trim().isEmpty ? '?' : o.lab.trim()[0].toUpperCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: gov ? AppColors.mint : AppColors.primaryTint,
            child: Text(initials,
                style: TextStyle(fontWeight: FontWeight.w800, color: gov ? AppColors.success : AppColors.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.lab, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (best && !o.demo) _Tag('Lowest price', AppColors.success, AppColors.mint),
                if (o.branches > 1) _Tag('${o.branches} branches', AppColors.primary, AppColors.primaryTint),
                if (gov) _Tag('Government', AppColors.success, AppColors.mint),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          if (priceText.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(priceText,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: o.price == null ? 13 : 18,
                      color: o.price == null
                          ? AppColors.textMuted
                          : (o.demo ? AppColors.primary : AppColors.success))),
              if (o.demo && o.price != null)
                Text(tr('approx.'), style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
              if (o.discountPrice != null)
                Text('Rs ${o.discountPrice!.toStringAsFixed(0)} online',
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ]),
        ]),
        if (range != null && o.price != null)
          Padding(
            padding: const EdgeInsets.only(left: 52, top: 10, right: 4),
            child: _PriceBar(price: o.price!, lo: range!.$1, hi: range!.$2, best: best, estimate: o.demo),
          ),
        if (area.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 52, top: 8),
            child: Row(children: [
              Icon(Icons.place_outlined, size: 15, color: AppColors.textMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text((o.branches > 1 ? '$area  (+${o.branches - 1} more)' : area),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.only(left: 44, top: 2),
          child: Row(children: [
            if (o.phone.isNotEmpty && !o.phoneDemo)
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.call_rounded, size: 16),
                label: Text(tr('Call')),
                onPressed: () => _call(context),
              ),
            if (o.lab.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.directions_rounded, size: 16),
                label: Text(tr('Directions')),
                onPressed: _directions,
              ),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: AppColors.textMuted),
              icon: const Icon(Icons.info_outline, size: 16),
              label: Text(tr('Details')),
              onPressed: () => _details(context),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// One number in the price summary ("Lowest Rs 450"), counting up when it appears.
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color, required this.rs});
  final String label;
  final double value;
  final Color color;
  final String Function(double) rs;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(color: color.withAlpha(22), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(rs(v.roundToDouble()),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
              ),
            ),
          ]),
        ),
      );
}

/// Where this lab's price sits between the cheapest and the most expensive lab. Grows in when shown.
class _PriceBar extends StatelessWidget {
  const _PriceBar({required this.price, required this.lo, required this.hi, required this.best, required this.estimate});
  final double price;
  final double lo;
  final double hi;
  final bool best;
  final bool estimate;

  @override
  Widget build(BuildContext context) {
    final f = hi > lo ? 0.12 + 0.88 * ((price - lo) / (hi - lo)).clamp(0.0, 1.0) : 1.0;
    final color = best
        ? AppColors.success
        : f < 0.5
            ? AppColors.green
            : f < 0.8
                ? AppColors.warning
                : AppColors.critical;
    return Semantics(
      label: 'Price compared with other labs',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 7,
          color: AppColors.border.withAlpha(120),
          alignment: AlignmentDirectional.centerStart,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: f),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              widthFactor: v,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: LinearGradient(colors: [color.withAlpha(estimate ? 110 : 170), color]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.fg, this.bg);
  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
      );
}

/// Searchable list of supported cities / tehsils (labs count shown). The city in use is ticked and shown first.
class CityPickerScreen extends StatefulWidget {
  const CityPickerScreen({super.key, required this.repository, this.current});
  final LabRepository repository;

  /// The city chosen now (ticked). When not given, the city saved in the profile is used.
  final String? current;

  @override
  State<CityPickerScreen> createState() => _CityPickerScreenState();
}

class _CityPickerScreenState extends State<CityPickerScreen> {
  late final Future<List<CityOption>> _future = widget.repository.cities();
  String _q = '';
  String? _current;

  static const _big = ['Lahore', 'Karachi', 'Islamabad', 'Rawalpindi', 'Faisalabad', 'Multan', 'Gujranwala', 'Sialkot'];

  @override
  void initState() {
    super.initState();
    _current = widget.current;
    if (_current == null) {
      widget.repository.myCity().then((c) {
        if (mounted && c != null) setState(() => _current = c);
      }).catchError((_) {});
    }
  }

  bool _isCurrent(String city) => _current != null && city.toLowerCase() == _current!.toLowerCase();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Your city'))),
      body: FutureBuilder<List<CityOption>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(message: tr('Could not load cities.'));
          final all = snap.data!;
          final q = _q.toLowerCase();
          final list = all.where((c) => q.isEmpty || '${c.city} ${c.district}'.toLowerCase().contains(q)).toList();
          // The city in use goes first.
          list.sort((a, b) => (_isCurrent(a.city) ? 0 : 1).compareTo(_isCurrent(b.city) ? 0 : 1));
          final big = [for (final n in _big) ...all.where((c) => c.city == n && c.labs > 0)];
          final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr('Search city or tehsil'),
                  filled: true,
                  fillColor: AppColors.card,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            // Big cities, one tap (hidden while searching).
            if (q.isEmpty && !typing && big.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final (i, c) in big.indexed)
                      FadeSlideIn(
                        index: i,
                        offset: 10,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(c.city),
                            selected: _isCurrent(c.city),
                            onSelected: (_) => Navigator.of(context).pop(c.city),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? EmptyView(
                      icon: Icons.location_off_outlined,
                      title: tr('City not found'),
                      message: tr('Try the district name or check the spelling.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: list.length,
                      itemBuilder: (_, i) => FadeSlideIn(child: _cityTile(list[i])),
                    ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _cityTile(CityOption c) {
    final on = _isCurrent(c.city);
    final hasLabs = c.labs > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () => Navigator.of(context).pop(c.city),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: on ? AppColors.mint : AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? AppColors.green : AppColors.border, width: on ? 1.6 : 1),
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: on ? AppColors.green : (hasLabs ? AppColors.primaryTint : AppColors.background),
              child: on
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                  : Text(c.city.isEmpty ? '?' : c.city[0],
                      style: TextStyle(fontWeight: FontWeight.w800, color: hasLabs ? AppColors.primary : AppColors.textMuted)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.city, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.deep)),
                Text(on ? tr('Your city now') : (c.district == c.city ? '${c.city} district' : c.district),
                    style: TextStyle(fontSize: 12, color: on ? AppColors.green : AppColors.textMuted)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                  color: hasLabs ? AppColors.mint : AppColors.background, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.biotech_outlined, size: 13, color: hasLabs ? AppColors.success : AppColors.textMuted),
                const SizedBox(width: 3),
                Text(hasLabs ? '${c.labs} labs' : tr('no labs yet'),
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: hasLabs ? AppColors.success : AppColors.textMuted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}


/// Every registered lab in a city (PHC list and others), searchable by name or area.
class AllLabsScreen extends StatefulWidget {
  const AllLabsScreen({super.key, required this.repository, required this.city, this.onChangeCity});
  final LabRepository repository;
  final String city;

  /// Shows a "change city" button in the app bar (used by the Nearby Laboratory Finder).
  final VoidCallback? onChangeCity;

  @override
  State<AllLabsScreen> createState() => _AllLabsScreenState();
}

class _AllLabsScreenState extends State<AllLabsScreen> {
  late final Future<LabOptions> _future = widget.repository.options(widget.city, const [], otherLimit: 2000);
  String _q = '';

  /// Which labs to show.
  _LabFilter _filter = _LabFilter.all;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Labs in ${widget.city}'),
        actions: [
          if (widget.onChangeCity != null)
            TextButton.icon(
              onPressed: widget.onChangeCity,
              icon: const Icon(Icons.location_on_outlined, size: 18),
              label: Text(tr('Change city')),
            ),
        ],
      ),
      body: FutureBuilder<LabOptions>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(message: tr('Could not load labs.'));
          final q = _q.toLowerCase();
          final all = snap.data!.otherLabs;
          final counts = {for (final f in _LabFilter.values) f: all.where(f.test).length};
          final withPhone = all.where((l) => l.phone.isNotEmpty && !l.phoneDemo).length;
          final list = all
              .where((l) => q.isEmpty || '${l.lab} ${l.branch} ${l.address}'.toLowerCase().contains(q))
              .where(_filter.test)
              .toList();
          final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
          return Column(children: [
            // Summary: how many labs, government and private (hidden while typing, to leave room).
            if (!typing)
              FadeSlideIn(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [AppColors.header, AppColors.primaryDeep]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(children: [
                    _count(all.length, tr('labs')),
                    _count(withPhone, tr('with phone')),
                    _count(counts[_LabFilter.chains]!, tr('chains')),
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Search lab name or area')),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(children: [
                // Only filters that have labs in this city are shown.
                for (final f in _LabFilter.values)
                  if (f == _LabFilter.all || counts[f]! > 0)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        avatar: Icon(f.icon, size: 16),
                        label: Text('${tr(f.label)} (${counts[f]})'),
                        selected: _filter == f,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
              ]),
            ),
            if (!typing)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Text('${list.length} labs · registered with the Punjab Healthcare Commission and other sources. '
                    'Where a lab has not published a phone or street address, none is shown. '
                    'To compare test prices, use Lab Test Price Comparison.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.border),
                itemBuilder: (_, i) => FadeSlideIn(child: _LabRow(offer: list[i], priceText: '')),
              ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _count(int n, String label) => Expanded(
        child: Column(children: [
          AnimatedCount(
              value: n, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12)),
        ]),
      );
}

/// Lab list filters that match the data: most labs are "PHC registered" with no ownership given,
/// so "government vs private" alone would leave most of the list out.
enum _LabFilter {
  all('All', Icons.apps_rounded),
  phone('With phone', Icons.call_outlined),
  chains('Chains', Icons.store_mall_directory_outlined),
  phc('PHC registered', Icons.verified_outlined),
  private('Private', Icons.business_outlined),
  government('Government', Icons.account_balance_outlined);

  const _LabFilter(this.label, this.icon);
  final String label;
  final IconData icon;

  bool test(LabOffer l) => switch (this) {
        _LabFilter.all => true,
        _LabFilter.phone => l.phone.isNotEmpty && !l.phoneDemo,
        _LabFilter.chains => l.branches > 1,
        _LabFilter.phc => l.labType.toLowerCase().contains('phc'),
        _LabFilter.private => _isPrivate(l),
        _LabFilter.government => _isGov(l),
      };
}


/// One line that shrinks on small phones instead of breaking ("Cheape / st").
Widget _segLabel(String text) =>
    FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
