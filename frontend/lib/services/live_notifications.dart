import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'api_client.dart';
import 'consultation_repository.dart';
import 'medicine_repository.dart';

/// Phone pop-up notifications for live events (new chat message, payment, prescription, issue reply…).
///
/// While the app is open or in the background, the live connection (WebSocket) is kept and every event
/// for this user shows as an Android notification — like WhatsApp while the app is running.
/// (When Android fully closes the app, messages wait on the server and appear when it is opened again;
/// pop-ups for a fully closed app would need Firebase Cloud Messaging.)
class LiveNotifications {
  LiveNotifications._();

  static final LiveNotifications instance = LiveNotifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  StreamSubscription? _sub;
  String _role = 'patient';
  int _id = 0;

  /// Called with the in-app link (e.g. /consultation/<id>) when a notification is tapped.
  void Function(String link)? onOpen;

  /// The consultation chat open on screen right now (no pop-up for it).
  String? openConsultationId;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> start(ApiClient api, {required bool isDoctor}) async {
    _role = isDoctor ? 'doctor' : 'patient';
    LiveEvents.instance.ensureConnected(api);
    if (!supported) return;
    if (!_ready) {
      try {
        await _plugin.initialize(
          const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
          onDidReceiveNotificationResponse: (r) {
            final link = r.payload;
            if (link != null && link.isNotEmpty) onOpen?.call(link);
          },
        );
        await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        _ready = true;
      } catch (e) {
        debugPrint('Notifications not available: $e');
        return;
      }
    }
    _sub ??= LiveEvents.instance.events.listen(_onEvent);
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }

  void _onEvent(Map<String, dynamic> e) {
    if (e['type'] == 'message') {
      final cid = '${e['consultation_id']}';
      final m = (e['message'] as Map?)?.cast<String, dynamic>() ?? const {};
      if (m['sender'] == _role || cid == openConsultationId) return; // my own message / chat already open
      final kind = '${m['kind']}';
      final title = switch (kind) {
        'payment' => 'Payment screenshot received',
        'payment_ok' => 'Payment confirmed',
        'payment_rejected' => 'Payment not confirmed',
        'prescription' => 'Prescription received',
        'clinic_visit' => 'Please visit the clinic',
        'summary' => 'Symptom check shared',
        'file' => 'New photo or file',
        'reminders' => 'Medicine reminders set',
        _ => m['sender'] == 'system' ? 'Consultation update' : 'New message',
      };
      _show(title, '${m['text'] ?? ''}', '/consultation/$cid', channel: 'messages');
    } else if (e['type'] == 'notification') {
      final link = '${e['link'] ?? ''}';
      if (link.startsWith('/consultation/')) return; // already shown from the message itself
      _show('${e['title'] ?? 'Notification'}', '${e['body'] ?? ''}', link, channel: 'alerts');
    }
  }

  Future<void> _show(String title, String body, String link, {required String channel}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        _id++ % 100000,
        title,
        body.length > 180 ? '${body.substring(0, 180)}…' : body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            channel == 'messages' ? 'Doctor chat messages' : 'Alerts',
            channelDescription: channel == 'messages'
                ? 'New messages, payments and prescriptions in online consultations'
                : 'Replies from support and other alerts',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: link,
      );
    } catch (e) {
      debugPrint('Could not show notification: $e');
    }
  }

  // ---------------- medicine alarms (work offline)
  static const _alarmKey = 'medicine_alarm_ids';
  bool _tzReady = false;

  void _initTimeZone() {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    final offset = DateTime.now().timeZoneOffset;
    var loc = tz.getLocation('Asia/Karachi');
    if (offset != const Duration(hours: 5)) {
      // Not Pakistan time: use any zone with the phone's current offset.
      for (final l in tz.timeZoneDatabase.locations.values) {
        if (l.currentTimeZone.offset == offset.inMilliseconds) {
          loc = l;
          break;
        }
      }
    }
    tz.setLocalLocation(loc);
    _tzReady = true;
  }

  /// Phone alarms at each dose time of every active medicine. They are set on the phone itself, so they
  /// ring even without internet or when the app is closed. Called whenever the medicine list loads.
  Future<void> syncMedicineAlarms(List<Medicine> meds) async {
    if (!supported || !_ready) return;
    try {
      _initTimeZone();
      final prefs = await SharedPreferences.getInstance();
      for (final id in prefs.getStringList(_alarmKey) ?? const <String>[]) {
        await _plugin.cancel(int.parse(id));
      }
      final ids = <String>[];
      final now = tz.TZDateTime.now(tz.local);
      final today = DateTime(now.year, now.month, now.day);
      const details = NotificationDetails(
        android: AndroidNotificationDetails('medicine_alarms', 'Medicine reminders',
            channelDescription: 'A reminder at each dose time (works without internet)',
            importance: Importance.max, priority: Priority.high),
      );
      var next = 300000;
      for (final m in meds) {
        final end = m.endDate == null ? null : DateTime(m.endDate!.year, m.endDate!.month, m.endDate!.day);
        if (end != null && end.isBefore(today)) continue;
        final start = m.startDate == null ? today : DateTime(m.startDate!.year, m.startDate!.month, m.startDate!.day);
        for (final t in m.times) {
          final p = t.split(':');
          final h = int.parse(p[0]), min = int.parse(p[1]);
          final title = 'Time for ${m.name}${m.strength.isEmpty ? '' : ' ${m.strength}'}';
          final body = m.instructions.isEmpty ? 'Open the app to mark it as taken.' : m.instructions;
          if (end != null && end.difference(today).inDays <= 30) {
            // A course with an end date: one alarm per remaining day, so it stops by itself.
            for (var d = start.isAfter(today) ? start : today; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
              final at = tz.TZDateTime(tz.local, d.year, d.month, d.day, h, min);
              if (at.isBefore(now)) continue;
              await _schedule(next, title, body, at, details, repeatDaily: false);
              ids.add('${next++}');
            }
          } else {
            var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, min);
            if (at.isBefore(now)) at = at.add(const Duration(days: 1));
            await _schedule(next, title, body, at, details, repeatDaily: true);
            ids.add('${next++}');
          }
          if (ids.length > 400) break; // Android keeps at most ~500 alarms per app
        }
      }
      await prefs.setStringList(_alarmKey, ids);
    } catch (e) {
      debugPrint('Could not set medicine alarms: $e');
    }
  }

  Future<void> _schedule(int id, String title, String body, tz.TZDateTime at, NotificationDetails details,
      {required bool repeatDaily}) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      at,
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: repeatDaily ? DateTimeComponents.time : null,
      payload: '/feature/33',
    );
  }

  /// Logging out or switching profile: remove this person's alarms from the phone.
  Future<void> clearMedicineAlarms() async {
    if (!supported || !_ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final id in prefs.getStringList(_alarmKey) ?? const <String>[]) {
        await _plugin.cancel(int.parse(id));
      }
      await prefs.remove(_alarmKey);
    } catch (_) {}
  }
}
