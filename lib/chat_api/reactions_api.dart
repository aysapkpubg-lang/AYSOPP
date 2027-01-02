import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// كل تفاعلات المحادثة من الخادم: {معرّف الرسالة: {المستخدم: الإيموجي}}
Future<Map<String, Map<String, String>>> fetchChatReactions(String otherUid) async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/$otherUid/reactions'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return {};
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data.map((msgId, users) =>
        MapEntry(msgId, Map<String, String>.from(users as Map)));
  } catch (_) {
    return {};
  }
}

/// يضيف التفاعل (emoji) أو يلغيه (null). ترجع true عند نجاح الحفظ
Future<bool> setChatReaction(String otherUid, String msgId, String? emoji) async {
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    final url = Uri.parse('$chatApiBase/api/chat/$otherUid/msg/$msgId/reaction');
    final res = emoji == null
        ? await http.delete(url, headers: headers)
        : await http.put(url, headers: headers, body: jsonEncode({'emoji': emoji}));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}
