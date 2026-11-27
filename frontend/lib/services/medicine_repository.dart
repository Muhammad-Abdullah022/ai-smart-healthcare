import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'live_notifications.dart';

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.salt,
    required this.strength,
    required this.form,
    required this.times,
    required this.instructions,
    this.allergyWarning,
    this.startDate,
    this.endDate,
    this.stock,
    this.daysLeft,
  });

  final String id;
  final String name;
  final String salt;
  final String strength;
  final String form;
  final List<String> times;
  final String instructions;
  final String? allergyWarning;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? stock;
  final int? daysLeft;

  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        id: j['id'] as String,
        name: j['name'] as String,
        salt: j['salt'] as String? ?? '',
        strength: j['strength'] as String? ?? '',
        form: j['form'] as String,
        times: (j['times'] as List).cast<String>(),
        instructions: j['instructions'] as String? ?? '',
        allergyWarning: j['allergy_warning'] as String?,
        startDate: DateTime.tryParse('${j['start_date'] ?? ''}'),
        endDate: DateTime.tryParse('${j['end_date'] ?? ''}'),
        stock: (j['stock'] as num?)?.toInt(),
        daysLeft: (j['days_left'] as num?)?.toInt(),
      );
}

class Dose {
  const Dose(this.medicineId, this.name, this.strength, this.time, this.status);

  final String medicineId;
  final String name;
  final String strength;
  final String time;
  final String status; // taken | skipped | missed | due | upcoming

  factory Dose.fromJson(Map<String, dynamic> j) => Dose(j['medicine_id'] as String, j['name'] as String,
      j['strength'] as String? ?? '', j['time'] as String, j['status'] as String);
}

/// Medicines, schedule and intake (features 32, 33, 35, 36).
class MedicineRepository {
  MedicineRepository(this.api);

  final ApiClient api;

  /// The device's UTC offset, so "today" and "missed" use local time.
  int get _offset => DateTime.now().timeZoneOffset.inMinutes;

  Future<List<Medicine>> list() async {
    final data = await api.get('/medicines') as List<dynamic>;
    final meds = data.map((e) => Medicine.fromJson(e as Map<String, dynamic>)).toList();
    // Phone alarms at every dose time — they ring even without internet.
    if (!ApiClient.offline.value) LiveNotifications.instance.syncMedicineAlarms(meds);
    return meds;
  }

  Future<Medicine> add(Map<String, dynamic> body, {bool confirmAllergy = false}) async {
    final data = await api.post('/medicines', body: {...body, 'confirm_allergy_override': confirmAllergy})
        as Map<String, dynamic>;
    return Medicine.fromJson(data);
  }

  Future<void> stop(String id) => api.post('/medicines/$id/stop');

  String get _todayPath => '/medicines/today?tz_offset_minutes=$_offset';

  Future<List<Dose>> today() async {
    await _flushPending();
    final data = await api.get(_todayPath) as List<dynamic>;
    return data.map((e) => Dose.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Marking a dose works offline too: it is saved on the phone and sent when the server is back.
  Future<void> logIntake(String medicineId, String time, String status) async {
    final day = _isoToday();
    try {
      await api.post('/medicines/$medicineId/intake?tz_offset_minutes=$_offset',
          body: {'time': time, 'status': status, 'day': day});
    } on ApiException catch (e) {
      if (e.code != 'offline' && e.code != 'timeout') rethrow;
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getStringList(_pendingKey) ?? [];
      pending.add(jsonEncode({'medicine_id': medicineId, 'time': time, 'status': status, 'day': day}));
      await prefs.setStringList(_pendingKey, pending);
      ApiClient.offline.value = true;
    }
    // Keep the saved copy of today's list in step, so the change shows even offline.
    final saved = await ApiClient.readCache(_todayPath);
    if (saved != null) {
      final list = [for (final d in jsonDecode(saved) as List) (d as Map).cast<String, dynamic>()];
      for (final d in list) {
        if (d['medicine_id'] == medicineId && d['time'] == time) d['status'] = status;
      }
      await ApiClient.writeCache(_todayPath, list);
    }
  }

  static const _pendingKey = 'pending_intake';

  static String _isoToday() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _flushPending() async {
    SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final pending = prefs.getStringList(_pendingKey) ?? [];
    if (pending.isEmpty) return;
    final left = <String>[];
    for (final p in pending) {
      final m = jsonDecode(p) as Map<String, dynamic>;
      try {
        await api.post('/medicines/${m['medicine_id']}/intake?tz_offset_minutes=$_offset',
            body: {'time': m['time'], 'status': m['status'], 'day': m['day']});
      } on ApiException catch (e) {
        if (e.code == 'offline' || e.code == 'timeout') left.add(p); // still offline: keep it
      }
    }
    await prefs.setStringList(_pendingKey, left);
  }

  Future<Map<String, dynamic>> adherence() async =>
      await api.get('/medicines/adherence') as Map<String, dynamic>;
}
