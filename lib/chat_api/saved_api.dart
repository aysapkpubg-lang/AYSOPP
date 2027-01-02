import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// محفوظاتي الخاصة من الخادم، الأحدث أولاً
Future<List<Map<String, dynamic>>> fetchMySavedPrivate() async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/me/saved'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return const [];
  }
}

/// يحفظ رسالة خاصة بنجمة، أو يزيلها. يرجع رسالة خطأ عند الفشل، أو null عند النجاح
Future<String?> setSavedPrivate({
  required String msgId,
  required String chatId,
  required String srcName,
  required bool saved,
}) async {
  if (!saved) {
    await deleteSavedPrivate(msgId);
    return null;
  }
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    final res = await http.put(
      Uri.parse('$chatApiBase/api/me/saved/$msgId'),
      headers: headers,
      body: jsonEncode({'chatId': chatId, 'srcName': srcName}),
    );
    return res.statusCode == 200 ? null : 'تعذّر حفظ الرسالة';
  } catch (_) {
    return 'تعذّر حفظ الرسالة';
  }
}

/// يزيل رسالة خاصة من محفوظاتي
Future<void> deleteSavedPrivate(String msgId) async {
  try {
    await http.delete(
      Uri.parse('$chatApiBase/api/me/saved/$msgId'),
      headers: await pmAuthHeaders(),
    );
  } catch (_) {}
}
