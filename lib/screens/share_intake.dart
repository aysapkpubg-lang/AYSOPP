import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'social_actions.dart';

/// مفتاح الـ Navigator الرئيسي للتطبيق، لفتح نافذة اختيار المحادثة من خارج الشاشات
final GlobalKey<NavigatorState> kAppNavigatorKey = GlobalKey<NavigatorState>();

/// استقبال النصوص والروابط التي يشاركها المستخدم من تطبيقات أخرى.
/// الجانب الأصلي (Android) يمرر النص عبر القناة 'aysopp/share'.
/// يُختار بعدها الشخص أو الجروب، ثم يُرسل النص إليه كرسالة.
class ShareIntake {
  static const MethodChannel _channel = MethodChannel('aysopp/share');
  static bool _started = false;

  /// يُستدعى مرة واحدة عند بدء التطبيق
  static void start() {
    if (_started) return;
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShare') {
        _handle(call.arguments as String?);
      }
    });
    // محتوى وصل والتطبيق مغلق: نقرأه بعد أول إطار
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePending());
  }

  static Future<void> _takePending() async {
    try {
      final text = await _channel.invokeMethod<String>('getPendingShare');
      _handle(text);
    } catch (_) {}
  }

  static void _handle(String? text) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = kAppNavigatorKey.currentContext;
      if (ctx == null) return;
      if (FirebaseAuth.instance.currentUser == null) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(content: Text('سجّل الدخول أولاً ثم أعد المشاركة')),
        );
        return;
      }
      forwardMessage(ctx, value, title: 'مشاركة إلى');
    });
  }
}
