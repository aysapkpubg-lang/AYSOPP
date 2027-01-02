import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;

import '../chat_api/server_auth.dart' show chatApiBase;
import 'pm_chat.dart' show pmAuthHeaders;

// نسخة احتياطية على الخادم بجانب Firebase: لا تغيّر أي عداد حالياً،
// وتُجهّز البيانات لنقل العداد إلى الخادم لاحقاً. أخطاؤها لا توقف التطبيق.

String _otherUidOf(String chatId, String me) {
  return chatId.split('_').firstWhere((p) => p != me, orElse: () => '');
}

/// يُطلق عند مسح سجل دردشة من شاشة الإجراءات، فتعيد الشاشة المفتوحة تحميل رسائلها
final ValueNotifier<String?> chatClearedNotice = ValueNotifier<String?>(null);

Future<void> syncChatClearToServer(String chatId, String me) async {
  final other = _otherUidOf(chatId, me);
  if (other.isEmpty) return;
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/chat/$other/clear'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

Future<void> syncChatMarkToServer(String chatId, String me, bool marked) async {
  final other = _otherUidOf(chatId, me);
  if (other.isEmpty) return;
  try {
    await http
        .patch(
          Uri.parse('$chatApiBase/api/chat/$other/mark-unread'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'marked': marked}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}
