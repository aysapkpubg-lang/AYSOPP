import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'chat_prefs.dart' show otherUidOfChat;
import 'server_auth.dart' show chatApiBase;

/// Saves (or clears, when empty) the draft of a private chat on the server.
Future<void> saveServerChatDraft(String chatId, String text) async {
  try {
    final other = otherUidOfChat(chatId);
    if (other == null) return;
    await http
        .patch(
          Uri.parse('$chatApiBase/api/chat/$other/draft'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

/// My private-chat drafts from the server: chatId -> text. Null on failure.
Future<Map<String, String>?> fetchServerChatDrafts() async {
  try {
    if (FirebaseAuth.instance.currentUser == null) return null;
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/chats/drafts'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, '$v'));
  } catch (_) {
    return null;
  }
}

/// Saves (or clears, when empty) the draft of a group on the server.
Future<void> saveServerGroupDraft(String groupId, String text) async {
  try {
    await http
        .patch(
          Uri.parse('$chatApiBase/api/group/$groupId/draft'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}
