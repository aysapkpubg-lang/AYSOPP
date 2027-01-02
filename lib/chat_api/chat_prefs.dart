import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// My per-chat preferences from the server: archived, muted, pinned.
/// Returns null if the request failed.
Future<List<Map<String, dynamic>>?> fetchChatPrefs() async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/chats/prefs'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  } catch (_) {
    return null;
  }
}

/// Saves one or more preferences for the chat with [otherUid]. Best effort.
Future<void> saveChatPref(
  String otherUid, {
  bool? archived,
  bool? muted,
  bool? pinned,
}) async {
  try {
    final body = <String, dynamic>{
      if (archived != null) 'archived': archived,
      if (muted != null) 'muted': muted,
      if (pinned != null) 'pinned': pinned,
    };
    if (body.isEmpty) return;
    await http
        .patch(
          Uri.parse('$chatApiBase/api/chat/$otherUid/prefs'),
          headers: await pmAuthHeaders(),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

/// The other user's uid from a chat id (the two uids joined by '_').
String? otherUidOfChat(String chatId) {
  final me = FirebaseAuth.instance.currentUser?.uid;
  if (me == null) return null;
  final other = chatId.split('_').firstWhere((p) => p != me, orElse: () => '');
  return other.isEmpty ? null : other;
}

/// A change made on this device, published so the home list updates at once
/// (without waiting for the server round-trip).
class ChatPrefEvent {
  const ChatPrefEvent(this.chatId, this.key, this.value);
  final String chatId;
  final String key; // 'archived' or 'pinned'
  final bool value;
}

final StreamController<ChatPrefEvent> chatPrefChanges =
    StreamController<ChatPrefEvent>.broadcast();

void emitChatPref(String chatId, String key, bool value) {
  chatPrefChanges.add(ChatPrefEvent(chatId, key, value));
}
