import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// ردودي السريعة من الخادم، الأقدم أولاً. تعيد null عند فشل الاتصال
Future<List<Map<String, dynamic>>?> fetchQuickReplies() async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/me/quick-replies'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return null;
  }
}

/// يضيف عبارة جديدة، أو يعدّل نص عبارة موجودة إن مُرر id. يعيد true عند النجاح
Future<bool> saveQuickReplyApi(String text, {String? id}) async {
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    final body = jsonEncode({'text': text});
    final res = id == null
        ? await http.post(
            Uri.parse('$chatApiBase/api/me/quick-replies'),
            headers: headers,
            body: body,
          )
        : await http.put(
            Uri.parse('$chatApiBase/api/me/quick-replies/$id'),
            headers: headers,
            body: body,
          );
    return res.statusCode == 200 || res.statusCode == 201;
  } catch (_) {
    return false;
  }
}

/// يحذف عبارة سريعة. يعيد true عند النجاح
Future<bool> deleteQuickReplyApi(String id) async {
  try {
    final res = await http.delete(
      Uri.parse('$chatApiBase/api/me/quick-replies/$id'),
      headers: await pmAuthHeaders(),
    );
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}
