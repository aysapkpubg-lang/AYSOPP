import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// Sends my presence to the server. Best effort.
Future<void> postMyPresence({required bool online, String? status}) async {
  try {
    if (FirebaseAuth.instance.currentUser == null) return;
    await http
        .post(
          Uri.parse('$chatApiBase/api/me/presence'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({
            'online': online,
            if (status != null) 'status': status,
          }),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

/// Another user's presence from the server: online, status, autoReply, lastSeenMs.
Future<Map<String, dynamic>?> fetchUserPresence(String authUid) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/users/$authUid/presence'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// Sends my busy/away state and auto-reply to the server (presence online flag unchanged).
Future<void> postMyStatusToServer({required String status, required String autoReply}) async {
  try {
    if (FirebaseAuth.instance.currentUser == null) return;
    await http
        .post(
          Uri.parse('$chatApiBase/api/me/presence'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({'status': status, 'autoReply': autoReply}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}
