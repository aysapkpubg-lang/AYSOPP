import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// إعدادات المستخدم، وتُحفظ في users/<uid>/settings
class AppSettings {
  AppSettings._();

  /// الوضع الداكن هو الافتراضي
  static final ValueNotifier<bool> darkMode = ValueNotifier(true);

  /// القيم المحمّلة في الذاكرة
  static Map<String, dynamic> values = {};

  /// القيم الافتراضية للمفاتيح المنطقية
  static const Map<String, bool> defaults = {
    'notify_messages': true,
    'notify_groups': true,
    'notify_notices': true,
    'hide_online': false,
    'hide_last_seen': false,
  };

  static bool flag(String key) =>
      (values[key] is bool) ? values[key] as bool : (defaults[key] ?? false);

  static DatabaseReference? _ref() {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return null;
    return FirebaseDatabase.instance.ref('users/${u.uid}/settings');
  }

  /// يُستدعى عند تسجيل الدخول أو الخروج
  static Future<void> load() async {
    final ref = _ref();
    if (ref == null) {
      values = {};
      darkMode.value = true;
      return;
    }
    try {
      final v = (await ref.get()).value;
      values = v is Map ? Map<String, dynamic>.from(v) : {};
    } catch (_) {
      // عند فشل القراءة نبقي القيم السابقة، حتى لا تتعطل خصوصية الإخفاء
    }
    darkMode.value = values['theme'] != 'light';
  }

  /// يحفظ قيمة واحدة ويطبّقها فوراً في الذاكرة
  static Future<void> set(String key, Object value) async {
    values[key] = value;
    if (key == 'theme') darkMode.value = value == 'dark';
    final ref = _ref();
    if (ref != null) await ref.child(key).set(value);
  }
}
