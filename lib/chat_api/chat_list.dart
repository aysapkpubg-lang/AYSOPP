import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// يحذف الدردشة من جهتي ورسائلي فيها. يعيد true عند النجاح
Future<bool> deleteChatOnServer(String other) async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/chat/$other'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يخفي الدردشة من قائمتي فقط، وتعود عند أول رسالة جديدة. يعيد true عند النجاح
Future<bool> hideChatOnServer(String other) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/chat/$other/hide'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Returns my chats from the server, or null if the request failed.
Future<List<Map<String, dynamic>>?> fetchServerChats() async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/chats'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  } catch (_) {
    return null;
  }
}
