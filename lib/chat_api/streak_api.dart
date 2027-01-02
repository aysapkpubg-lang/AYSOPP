import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// حالة السلسلة لمحادثة خاصة من الخادم: {s, c, a, allow}، أو null عند التعذّر
Future<Map<String, dynamic>?> fetchStreak(String otherUid) async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/$otherUid/streak'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return null;
    return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
  } catch (_) {
    return null;
  }
}
