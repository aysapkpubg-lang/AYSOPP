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
  static final StreamController<Map<String, dynamic>> _typingCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get typingEvents => _typingCtrl.stream;
  static final StreamController<Map<String, dynamic>> _reactCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get reactionEvents => _reactCtrl.stream;
  static final StreamController<Map<String, dynamic>> _pinCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get pinEvents => _pinCtrl.stream;
  static final StreamController<Map<String, dynamic>> _blockCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get blockEvents => _blockCtrl.stream;
  static final StreamController<Map<String, dynamic>> _bubbleCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get bubbleEvents => _bubbleCtrl.stream;
  static final StreamController<Map<String, dynamic>> _streakCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get streakEvents => _streakCtrl.stream;
  static final StreamController<Map<String, dynamic>> _savedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get savedEvents => _savedCtrl.stream;
  static final StreamController<Map<String, dynamic>> _groupCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get groupEvents => _groupCtrl.stream;
  static final StreamController<Map<String, dynamic>> _groupTypingCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get groupTypingEvents => _groupTypingCtrl.stream;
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
              } else if (event == 'typing') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _typingCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'reaction') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _reactCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'pin') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _pinCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'block') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _blockCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'bubble') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _bubbleCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'streak') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _streakCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'group_typing') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _groupTypingCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'group') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _groupCtrl.add(Map<String, dynamic>.from(data));
              } else if (event == 'saved') {
                final data = jsonDecode(line.substring(5).trim());
                if (data is Map) _savedCtrl.add(Map<String, dynamic>.from(data));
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
