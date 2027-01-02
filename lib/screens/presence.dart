import '../chat_api/presence_api.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/widgets.dart';

import 'app_settings.dart';

class Presence {
  static StreamSubscription<DatabaseEvent>? _sub;
  static StreamSubscription<dynamic>? _beat;

  // هل التطبيق في المقدمة؟ الحالة "متصل" تعني أن المستخدم فعلاً داخل التطبيق
  static bool _foreground = true;
  static final _LifecycleObserver _lifecycle = _LifecycleObserver();

  // يُكتب الحالة الحالية بحسب المقدمة وإعدادات الخصوصية
  static Future<void> _applyForeground(bool fg) async {
    _foreground = fg;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _sub == null) return;
    await FirebaseDatabase.instance
        .ref('presence/${user.uid}')
        .set(_payload(online: fg));
    postMyPresence(online: fg && !AppSettings.flag('hide_online'));
    await _lastSeenRef(user.uid).set(ServerValue.timestamp);
  }

  // آخر ظهور في عقدة مستقلة: لها قواعد خصوصية مستقلة (إخفاء واستثناءات)
  static DatabaseReference _lastSeenRef(String uid) =>
      FirebaseDatabase.instance.ref('last_seen/$uid');

  // ما يُكتب في presence/<uid> بحسب إعدادات الخصوصية
  static Map<String, Object?> _payload({required bool online}) {
    final hideOnline = AppSettings.flag('hide_online');
    // آخر ظهور لا يُكتب هنا، بل في last_seen/<uid>
    return {
      'online': online && !hideOnline,
    };
  }

  // يُستدعى بعد تسجيل الدخول
  static void start() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _sub != null) return;

    final db = FirebaseDatabase.instance;
    final myRef = db.ref('presence/${user.uid}');

    _sub = db.ref('.info/connected').onValue.listen((event) async {
      if (event.snapshot.value != true) return;
      // نقرأ الإعدادات قبل الكتابة حتى تُطبَّق خصوصية المستخدم
      await AppSettings.load();
      // عند انقطاع الاتصال يصبح المستخدم غير متصل تلقائياً
      await myRef.onDisconnect().set(_payload(online: false));
      await _lastSeenRef(user.uid).onDisconnect().set(ServerValue.timestamp);
      // الاتصال وحده لا يعني الحضور: نكتب "متصل" فقط إذا كان التطبيق في المقدمة
      await myRef.set(_payload(online: _foreground));
      postMyPresence(online: _foreground && !AppSettings.flag('hide_online'));
      await _lastSeenRef(user.uid).set(ServerValue.timestamp);
    });
    WidgetsBinding.instance.removeObserver(_lifecycle);
    WidgetsBinding.instance.addObserver(_lifecycle);
    _beat?.cancel();
    _beat = Stream.periodic(const Duration(seconds: 60)).listen((_) {
      if (_foreground) {
        postMyPresence(online: !AppSettings.flag('hide_online'));
      }
    });
  }

  // يُعيد تطبيق الخصوصية فوراً بعد تغيير الإعداد
  static Future<void> reapply() async {
    await _sub?.cancel();
    _sub = null;
    start();
  }

  // يُستدعى قبل تسجيل الخروج
  static Future<void> stop() async {
    final user = FirebaseAuth.instance.currentUser;
    WidgetsBinding.instance.removeObserver(_lifecycle);
    await _sub?.cancel();
    _sub = null;
    _beat?.cancel();
    _beat = null;
    if (user != null) {
      postMyPresence(online: false);
      await FirebaseDatabase.instance
          .ref('presence/${user.uid}')
          .set(_payload(online: false));
      await _lastSeenRef(user.uid).set(ServerValue.timestamp);
    }
  }
}

// يراقب دورة حياة التطبيق: الخروج للخلفية يجعل المستخدم غير متصل
class _LifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Presence._applyForeground(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      Presence._applyForeground(false);
    }
  }
}

bool isOnline(Map<dynamic, dynamic>? data) => data?['online'] == true;

String presenceText(Map<dynamic, dynamic>? data) {
  if (isOnline(data)) return 'متصل';
  final last = data?['lastSeen'];
  if (last is! int) return 'غير متصل';

  final diff = DateTime.now()
      .difference(DateTime.fromMillisecondsSinceEpoch(last));
  if (diff.inMinutes < 1) return 'آخر ظهور الآن';
  if (diff.inMinutes < 60) return 'آخر ظهور منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'آخر ظهور منذ ${diff.inHours} س';
  return 'آخر ظهور منذ ${diff.inDays} ي';
}
