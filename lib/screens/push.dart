import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/services.dart';

/// رابط خادم الإشعارات على Vercel (الرابط الدائم للإنتاج).
const String kNotifyBase = 'https://aysopp-notify.vercel.app/api/notify';

/// الإشعارات: تسجيل رمز الجهاز وإرسال طلب الإشعار للخادم.
class Push {
  static const MethodChannel _channel = MethodChannel('aysopp/fcm');

  /// يُستدعى بعد تسجيل الدخول: يطلب الإذن ويحفظ رمز الجهاز في fcm_tokens/<uid>.
  static Future<void> register() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await _channel.invokeMethod('requestPermission');
      final token = await _channel.invokeMethod<String>('getToken');
      if (token == null || token.isEmpty) return;
      await FirebaseDatabase.instance.ref('fcm_tokens/${user.uid}').set(token);
    } catch (_) {
      // الإشعارات ليست ضرورية لعمل التطبيق، فلا نوقفه عند الفشل
    }
  }

  /// يُستدعى بعد إرسال رسالة خاصة ناجحة.
  static Future<void> notifyPrivate(String chatId, String messageId) =>
      _send('private', {'chatId': chatId, 'messageId': messageId});

  /// يُستدعى بعد إرسال رسالة في مجموعة ناجحة.
  static Future<void> notifyGroup(String groupId, String messageId) =>
      _send('group', {'groupId': groupId, 'messageId': messageId});

  static Future<void> _send(String path, Map<String, String> body) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final idToken = await user.getIdToken();
      final req = await client.postUrl(Uri.parse('$kNotifyBase/$path'));
      req.headers.contentType = ContentType.json;
      req.headers.set('Authorization', 'Bearer $idToken');
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 25));
      await res.drain<void>();
    } catch (_) {
      // فشل الإشعار لا يؤثر على الرسالة نفسها
    } finally {
      client.close();
    }
  }
}
