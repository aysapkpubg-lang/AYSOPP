import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// النظام المفتوح حالياً (الدردشات أو ميفو)، ويُحفظ ليبدأ منه التطبيق.
class LastSystem {
  LastSystem._();

  static const String chats = 'chats';
  static const String mevo = 'mevo';
  static const String _none = 'none';

  static const _storage = FlutterSecureStorage();
  static const _key = 'last_system';

  /// النظام المعروض الآن، و null تعني شاشة اختيار النظام.
  static final ValueNotifier<String?> current = ValueNotifier<String?>(null);

  /// آخر نظام محفوظ. من لم يُحفظ له شيء يبدأ من الدردشات.
  static Future<String?> read() async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved == _none) return null;
      return saved == mevo ? mevo : chats;
    } catch (_) {
      return chats;
    }
  }

  /// يعرض النظام المطلوب ويحفظه.
  static Future<void> open(String? system) async {
    current.value = system;
    try {
      await _storage.write(key: _key, value: system ?? _none);
    } catch (_) {
      // الحفظ اختياري
    }
  }
}
