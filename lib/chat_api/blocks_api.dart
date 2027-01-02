import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// قائمة المستخدمين الذين حظرتهم، من الخادم
Future<List<Map<String, dynamic>>> fetchMyBlocks() async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/blocks'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return const [];
  }
}

/// حالة الحظر داخل الدردشة: هل حظرتُه، وهل حظرني
Future<({bool iBlockedThem, bool blockedByOther})> fetchChatBlockState(
    String otherUid) async {
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/$otherUid/block-state'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) {
      return (iBlockedThem: false, blockedByOther: false);
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      iBlockedThem: data['iBlockedThem'] == true,
      blockedByOther: data['blockedByOther'] == true,
    );
  } catch (_) {
    return (iBlockedThem: false, blockedByOther: false);
  }
}

/// يحظر المستخدم أو يلغي حظره على الخادم
Future<void> setServerBlock(String otherUid, bool blocked) async {
  try {
    final headers = await pmAuthHeaders();
    final url = Uri.parse('$chatApiBase/api/blocks/$otherUid');
    if (blocked) {
      await http.put(url, headers: headers);
    } else {
      await http.delete(url, headers: headers);
    }
  } catch (_) {}
}
