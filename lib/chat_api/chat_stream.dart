import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// بث فوري من الخادم (Server-Sent Events): يعطي معرّف الدردشة عند وصول رسالة جديدة لي.
/// إذا انقطع البث يُعاد الاتصال تلقائياً، والسحب الدوري يبقى احتياطاً.
class ChatStream {
  ChatStream._();

  static final StreamController<String> _ctrl =
      StreamController<String>.broadcast();
  static Stream<String> get events => _ctrl.stream;
  static bool _running = false;

  static void start() {
    if (_running) return;
    _running = true;
    _loop();
  }

  static void stop() {
    _running = false;
  }

  static Future<void> _loop() async {
    var delay = const Duration(seconds: 2);
    while (_running) {
      final client = http.Client();
      try {
        final headers = await pmAuthHeaders();
        final req = http.Request('GET', Uri.parse('$chatApiBase/api/chat/stream'))
          ..headers.addAll(headers)
          ..headers['Accept'] = 'text/event-stream';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode == 200) {
          delay = const Duration(seconds: 2);
          String? event;
          await for (final line in res.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
            if (line.startsWith('event:')) {
              event = line.substring(6).trim();
            } else if (line.startsWith('data:')) {
              if (event == 'message') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map && data['chatId'] is String) {
                  _ctrl.add(data['chatId'] as String);
                }
              }
            } else if (line.isEmpty) {
              event = null;
            }
          }
        }
      } catch (_) {
        // ينتقل إلى إعادة الاتصال
      } finally {
        client.close();
      }
      if (!_running) break;
      await Future.delayed(delay);
      if (delay < const Duration(seconds: 30)) delay = delay * 2;
    }
  }
}
