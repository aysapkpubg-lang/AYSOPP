import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// إعدادات المستخدم، وتُحفظ في users/<uid>/settings
class AppSettings {
  AppSettings._();

  /// الوضع الداكن هو الافتراضي
  static final ValueNotifier<bool> darkMode = ValueNotifier(true);

  /// وضع الدردشة: 'chat' (الافتراضي) أو 'chat_pm'
  static final ValueNotifier<String> chatMode = ValueNotifier('chat');

  /// مفتاح إظهار وضع CHAT PM. مخفي حالياً، والكود باقٍ لإعادة تفعيله لاحقاً
  static const bool chatPmEnabled = false;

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
  static String? _loadedUid;

  static Future<void> load() async {
    // عند تغيّر الحساب لا نُبقي إعدادات الحساب السابق في الذاكرة
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != _loadedUid) {
      values = {};
      _loadedUid = uid;
    }
    final ref = _ref();
    if (ref == null) {
      values = {};
      darkMode.value = true;
      chatMode.value = 'chat';
      return;
    }
    try {
      final v = (await ref.get()).value;
      values = v is Map ? Map<String, dynamic>.from(v) : {};
    } catch (_) {
      // عند فشل القراءة نبقي القيم السابقة، حتى لا تتعطل خصوصية الإخفاء
    }
    darkMode.value = values['theme'] != 'light';
    chatMode.value =
        chatPmEnabled && values['chat_mode'] == 'chat_pm' ? 'chat_pm' : 'chat';
  }

  /// يحفظ قيمة واحدة ويطبّقها فوراً في الذاكرة
  static Future<void> set(String key, Object value) async {
    values[key] = value;
    if (key == 'theme') darkMode.value = value == 'dark';
    if (key == 'chat_mode') {
      chatMode.value = value == 'chat_pm' ? 'chat_pm' : 'chat';
    }
    final ref = _ref();
    if (ref != null) await ref.child(key).set(value);
  }
}
