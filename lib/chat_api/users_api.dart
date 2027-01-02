import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// معرّف حساب المستخدم من اسمه، من الخادم. يعيد null إن لم يوجد أو فشل الطلب
Future<String?> findUidByUsername(String username) async {
  final name = username.trim().replaceFirst('@', '').toLowerCase();
  if (name.isEmpty) return null;
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/users/by-username/${Uri.encodeComponent(name)}'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final uid = (jsonDecode(res.body) as Map)['authUid'];
    return uid is String && uid.isNotEmpty ? uid : null;
  } catch (_) {
    return null;
  }
}
