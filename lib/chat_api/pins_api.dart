import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// التثبيتات الحالية للمحادثة من الخادم، الأحدث أولاً
Future<List<Map<String, dynamic>>> fetchChatPins(String otherUid) async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/$otherUid/pins'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return const [];
  }
}

/// يثبّت الرسالة أو يلغي تثبيتها. يرجع رسالة خطأ عند الفشل، أو null عند النجاح
Future<String?> setChatPin(String otherUid, String msgId, bool pin) async {
  try {
    final headers = await pmAuthHeaders();
    final url = Uri.parse('$chatApiBase/api/chat/$otherUid/msg/$msgId/pin');
    final res = pin
        ? await http.put(url, headers: headers)
        : await http.delete(url, headers: headers);
    if (res.statusCode == 200) return null;
    if (res.statusCode == 409) {
      return 'وصلت للحد الأقصى (5) من الرسائل المثبتة. ألغِ تثبيت رسالة أولاً';
    }
    return 'تعذّر تحديث التثبيت';
  } catch (_) {
    return 'تعذّر تحديث التثبيت';
  }
}
