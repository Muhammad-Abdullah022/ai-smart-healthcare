import 'api_client.dart';

/// Family profiles, child vaccination, blood donors and the weekly health summary.
class CareRepository {
  CareRepository(this.api);

  final ApiClient api;

  // ---------------- family
  Future<({List<FamilyMember> members, bool canManage})> family() async {
    final d = await api.get('/family') as Map<String, dynamic>;
    return (
      members: [for (final m in d['members'] as List) FamilyMember.fromJson(m as Map<String, dynamic>)],
      canManage: d['can_manage'] as bool? ?? false,
    );
  }

  Future<FamilyMember> addMember(Map<String, dynamic> body) async =>
      FamilyMember.fromJson(await api.post('/family', body: body) as Map<String, dynamic>);

  Future<void> removeMember(String id) => api.delete('/family/$id');

  // ---------------- vaccination
  Future<List<Child>> children() async =>
      [for (final c in await api.get('/children') as List) Child.fromJson(c as Map<String, dynamic>)];

  Future<Child> addChild(String name, DateTime dob, String gender) async =>
      Child.fromJson(await api.post('/children', body: {
        'name': name,
        'date_of_birth': _iso(dob),
        'gender': gender,
      }) as Map<String, dynamic>);

  Future<void> deleteChild(String id) => api.delete('/children/$id');

  Future<Child> markGiven(String childId, String key, DateTime on) async => Child.fromJson(
      await api.post('/children/$childId/vaccines/$key', body: {'given_on': _iso(on)}) as Map<String, dynamic>);

  Future<Child> unmarkGiven(String childId, String key) async =>
      Child.fromJson(await api.delete('/children/$childId/vaccines/$key') as Map<String, dynamic>);

  // ---------------- blood donors
  Future<Map<String, dynamic>?> myDonor() async => (await api.get('/donors/me') as Map?)?.cast<String, dynamic>();

  Future<Map<String, dynamic>> saveDonor(Map<String, dynamic> body) async =>
      (await api.put('/donors/me', body: body) as Map).cast<String, dynamic>();

  Future<void> leaveDonors() => api.delete('/donors/me');

  Future<Map<String, dynamic>> searchDonors(String group, String city) async => (await api.get(
          '/donors/search?blood_group=${Uri.encodeQueryComponent(group)}&city=${Uri.encodeQueryComponent(city)}') as Map)
      .cast<String, dynamic>();

  Future<Map<String, dynamic>> requestBlood(Map<String, dynamic> body) async =>
      (await api.post('/blood-requests', body: body) as Map).cast<String, dynamic>();

  Future<List<Map<String, dynamic>>> bloodRequests() async =>
      [for (final r in await api.get('/blood-requests') as List) (r as Map).cast<String, dynamic>()];

  Future<void> respond(String id, bool accept) => api.post('/blood-requests/$id/respond', body: {'accept': accept});
  Future<void> closeRequest(String id) => api.post('/blood-requests/$id/close');

  // ---------------- weekly summary
  Future<Map<String, dynamic>> weeklySummary() async =>
      (await api.get('/summary/weekly') as Map).cast<String, dynamic>();

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class FamilyMember {
  FamilyMember.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['full_name'] as String? ?? '',
        relation = j['relation'] as String? ?? 'other',
        age = (j['age'] as num?)?.toInt(),
        gender = j['gender'] as String? ?? '',
        bloodGroup = j['blood_group'] as String? ?? 'Unknown',
        isMain = j['is_main'] as bool? ?? false,
        isCurrent = j['is_current'] as bool? ?? false;

  final String id;
  final String name;
  final String relation;
  final int? age;
  final String gender;
  final String bloodGroup;
  final bool isMain;
  final bool isCurrent;
}

class VaccineDose {
  VaccineDose.fromJson(Map<String, dynamic> j)
      : key = j['key'] as String,
        vaccine = j['vaccine'] as String,
        protects = j['protects_against'] as String? ?? '',
        age = j['age'] as String? ?? '',
        due = DateTime.parse(j['due_date'] as String),
        status = j['status'] as String,
        givenOn = j['given_on'] == null ? null : DateTime.tryParse(j['given_on'] as String);

  final String key;
  final String vaccine;
  final String protects;
  final String age;
  final DateTime due;
  final String status; // given | overdue | due | upcoming
  final DateTime? givenOn;
}

class Child {
  Child.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        gender = j['gender'] as String? ?? '',
        dob = DateTime.parse(j['date_of_birth'] as String),
        doses = [for (final d in j['doses'] as List) VaccineDose.fromJson(d as Map<String, dynamic>)],
        given = (j['given'] as num?)?.toInt() ?? 0,
        total = (j['total'] as num?)?.toInt() ?? 0,
        overdue = (j['overdue'] as num?)?.toInt() ?? 0,
        source = j['source'] as String? ?? '';

  final String id;
  final String name;
  final String gender;
  final DateTime dob;
  final List<VaccineDose> doses;
  final int given;
  final int total;
  final int overdue;
  final String source;

  VaccineDose? get next => doses.where((d) => d.status != 'given').firstOrNull;
}
