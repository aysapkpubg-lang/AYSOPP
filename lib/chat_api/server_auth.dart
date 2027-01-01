import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// عنوان سيرفر الدردشات
const chatApiBase = 'https://aysopp.mrfqy.com';

/// معرّف عميل Google (Web) لسيرفر AYSOPP. عام وليس سراً
const _serverClientId =
    '821733882714-orq3inpj20alu5dju60vs6m1ao60nms8.apps.googleusercontent.com';

const _tokenKey = 'aysopp_session_token';

/// معرّف عميل الخادم لتمريره لـGoogle Sign-In حتى يصدر التوكن لتطبيقنا
String get googleServerClientId => _serverClientId;

/// يرسل توكن Google للسيرفر ويحفظ جلسته. لا يرمي خطأ: فشله لا يمنع الدخول عبر Firebase
Future<void> linkServerSession(String? idToken) async {
  if (idToken == null) return;
  try {
    final res = await http.post(
      Uri.parse('$chatApiBase/api/auth/google'),
      headers: {'Authorization': 'Bearer $idToken'},
    ).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      await _storage.write(key: _tokenKey, value: body['token'] as String);
    }
  } catch (_) {}
}
const _storage = FlutterSecureStorage();

/// يسجّل الدخول بحساب Google، ويرسل التوكن للسيرفر للتحقق منه.
/// يعيد بيانات المستخدم من السيرفر، أو null إذا ألغى المستخدم الاختيار.
Future<Map<String, dynamic>?> signInWithGoogleToServer() async {
  final google = GoogleSignIn(
    scopes: ['email'],
    // على الويب نحتاج معرّف العميل نفسه. على الأندرويد يكفي serverClientId
    clientId: kIsWeb ? _serverClientId : null,
    serverClientId: _serverClientId,
  );
  try {
    await google.signOut();
  } catch (_) {}

  final account = await google.signIn();
  if (account == null) return null;

  final auth = await account.authentication;
  final idToken = auth.idToken;
  if (idToken == null) {
    throw Exception('لم يصل توكن من Google');
  }

  // نرسل توكن Google مرة واحدة فقط، ونحفظ توكن الجلسة الذي يصدره السيرفر
  final res = await http.post(
    Uri.parse('$chatApiBase/api/auth/google'),
    headers: {'Authorization': 'Bearer $idToken'},
  );
  if (res.statusCode != 200) {
    throw Exception('رفض السيرفر الدخول (${res.statusCode})');
  }

  final body = jsonDecode(res.body) as Map<String, dynamic>;
  await _storage.write(key: _tokenKey, value: body['token'] as String);
  return body['user'] as Map<String, dynamic>;
}

/// التوكن المحفوظ للاستخدام في طلبات السيرفر (أو null إذا لم يسجّل الدخول)
Future<String?> savedIdToken() => _storage.read(key: _tokenKey);

/// يمسح الجلسة المحلية عندما يرفضها السيرفر (401)، فيطلب التطبيق الدخول من جديد
Future<void> clearExpiredSession() => _storage.delete(key: _tokenKey);

/// يمسح التوكن المحفوظ ويخرج من Google
Future<void> signOutFromServer() async {
  // نلغي الجلسة على السيرفر أولاً، ثم نمسحها محلياً
  final token = await _storage.read(key: _tokenKey);
  if (token != null) {
    try {
      await http.post(
        Uri.parse('$chatApiBase/api/auth/logout'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }
  await _storage.delete(key: _tokenKey);
  try {
    await GoogleSignIn().signOut();
  } catch (_) {}
}
