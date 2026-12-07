import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// "Demo prices" switch (Settings). Demo prices are made up for the app demo and always labelled.
class DemoPrices {
  static const _key = 'show_demo_lab_prices';

  static Future<bool> enabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> set(bool on) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {}
  }
}

class LabOffer {
  LabOffer.fromJson(Map<String, dynamic> j)
      : lab = j['lab'] as String? ?? '',
        branch = j['branch'] as String? ?? '',
        address = j['address'] as String? ?? '',
        phone = j['phone'] as String? ?? '',
        labType = j['lab_type'] as String? ?? '',
        publishedName = j['published_name'] as String? ?? '',
        price = (j['price_pkr'] as num?)?.toDouble(),
        discountPrice = (j['discount_price_pkr'] as num?)?.toDouble(),
        sourceUrl = j['source_url'] as String? ?? '',
        checked = j['checked'] as String? ?? '',
        notes = j['notes'] as String? ?? '',
        branches = j['branches'] as int? ?? 1,
        demo = j['demo'] as bool? ?? false,
        phoneDemo = j['phone_demo'] as bool? ?? false,
        addressDemo = j['address_demo'] as bool? ?? false;

  final String lab;
  final String branch;
  final String address;
  final String phone;
  final String labType;
  final String publishedName;
  final double? price;

  /// Lower price some listings show for online booking (e.g. InstaCare).
  final double? discountPrice;
  final String sourceUrl;
  final String checked;
  final String notes;

  /// How many branches this lab has in the city.
  final int branches;

  /// An estimated demo price (only when "Estimated prices" is on). Never a real published price.
  final bool demo;

  /// The lab did not publish a phone / street address; the app shows a demo one (flagged).
  final bool phoneDemo;
  final bool addressDemo;
}

class TestLabs {
  TestLabs.fromJson(Map<String, dynamic> j)
      : asked = j['asked'] as String,
        nameEn = j['name_en'] as String,
        offers = (j['offers'] as List<dynamic>).map((o) => LabOffer.fromJson(o as Map<String, dynamic>)).toList();

  final String asked;
  final String nameEn;
  final List<LabOffer> offers;
}

class LabOptions {
  LabOptions.fromJson(Map<String, dynamic> j)
      : city = j['city'] as String,
        knownCity = j['known_city'] as bool? ?? false,
        tests = (j['tests'] as List<dynamic>).map((t) => TestLabs.fromJson(t as Map<String, dynamic>)).toList(),
        otherLabs = (j['labs_without_prices'] as List<dynamic>)
            .map((o) => LabOffer.fromJson(o as Map<String, dynamic>))
            .toList(),
        otherTotal = j['other_total'] as int? ?? 0,
        note = j['note'] as String? ?? '',
        directoryUrl = j['directory_url'] as String? ?? '';

  final String city;
  final bool knownCity;
  final List<TestLabs> tests;
  final List<LabOffer> otherLabs;

  /// How many labs in the city have no published price for these tests (only some are in [otherLabs]).
  final int otherTotal;
  final String note;
  final String directoryUrl;
}

class CityOption {
  CityOption.fromJson(Map<String, dynamic> j)
      : city = j['city'] as String,
        district = j['district'] as String? ?? '',
        labs = j['labs'] as int? ?? 0;

  final String city;
  final String district;
  final int labs;
}

/// Answers kept in memory for a few minutes, shared by every screen that uses the same server connection.
/// Opening "Labs", "Compare prices" or the city list again is then instant.
class _Memo {
  final Map<String, (DateTime, Object?)> _m = {};

  Future<T> get<T>(String key, Duration ttl, Future<T> Function() load) async {
    final hit = _m[key];
    if (hit != null && hit.$1.isAfter(DateTime.now())) return hit.$2 as T;
    final v = await load();
    _m[key] = (DateTime.now().add(ttl), v);
    return v;
  }

  void put(String key, Object? value, Duration ttl) => _m[key] = (DateTime.now().add(ttl), value);
}

final Expando<_Memo> _memos = Expando('lab-memo');

/// Labs, published test prices and the user's city (features 5–7).
class LabRepository {
  LabRepository(this.api);

  final ApiClient api;

  _Memo get _memo => _memos[api] ??= _Memo();

  Future<List<CityOption>> cities() => _memo.get('cities', const Duration(minutes: 30), () async {
        final data = await api.get('/labs/cities') as List<dynamic>;
        return data.map((c) => CityOption.fromJson(c as Map<String, dynamic>)).toList();
      });

  Future<LabOptions> options(String city, List<String> tests, {int otherLimit = 8}) async {
    final q = [
      'city=${Uri.encodeQueryComponent(city)}',
      'other_limit=$otherLimit',
      'demo=${await DemoPrices.enabled()}',
      for (final t in tests) 'tests=${Uri.encodeQueryComponent(t)}',
    ].join('&');
    return _memo.get('options?$q', const Duration(minutes: 5),
        () async => LabOptions.fromJson(await api.get('/labs/options?$q') as Map<String, dynamic>));
  }

  /// Standard tests (English names) and how many labs in the city publish a price for each.
  Future<List<({String key, String name, int labsWithPrice})>> tests(String city) async {
    final demo = await DemoPrices.enabled();
    return _memo.get('tests:$city:$demo', const Duration(minutes: 10), () async {
      final data = await api.get('/labs/tests?city=${Uri.encodeQueryComponent(city)}&demo=$demo') as List<dynamic>;
      return [
        for (final t in data.cast<Map<String, dynamic>>())
          (key: t['key'] as String, name: t['name'] as String, labsWithPrice: t['labs_with_price'] as int? ?? 0)
      ];
    });
  }

  Future<String?> myCity() => _memo.get('my-city', const Duration(minutes: 2), () async {
        final p = await api.get('/profile') as Map<String, dynamic>;
        final c = p['city'] as String?;
        return c == null || c.isEmpty ? null : c;
      });

  Future<void> saveCity(String city) async {
    _memo.put('my-city', city, const Duration(minutes: 2));
    await api.patch('/profile', body: {'city': city});
  }
}
