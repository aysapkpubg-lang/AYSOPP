import 'dart:convert';

import 'package:http/http.dart' as http;

import '../chat_api/server_auth.dart' show chatApiBase;
import 'pm_chat.dart' show pmAuthHeaders;

// نسخة احتياطية لرسائل الجروب على الخادم بجانب Firebase: لا تغيّر ما يراه المستخدم،
// وأخطاؤها لا توقف الإرسال.
Future<void> syncGroupMessageToServer(
    String gid, String id, String text, Object? replyTo) async {
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/group/$gid/messages'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'id': id,
            'text': text,
            if (replyTo != null) 'replyTo': replyTo,
          }),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}
