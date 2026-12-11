import 'dart:math';

import 'telegram_secrets.dart';

/// اختيار بوت تليجرام عشوائياً لتوزيع الحمل بين البوتات على كل الأجهزة.
///
/// كل file_id مرتبط بالبوت الذي رفع الملف، لذلك نحفظ رقم البوت مع المعرّف
/// بهذه الصيغة: "رقم:file_id". المعرّفات القديمة بدون رقم تُحمَّل بالتوكن الأساسي.
class TelegramBots {
  TelegramBots._();

  static final Random _random = Random();

  static List<String> get _tokens => kTelegramBotTokens.isEmpty
      ? [kTelegramBotToken]
      : kTelegramBotTokens;

  /// يختار بوتاً عشوائياً ويعيد رقمه وتوكنه
  static BotPick next() {
    final index = _random.nextInt(_tokens.length);
    return BotPick(index, _tokens[index]);
  }

  /// يحوّل file_id مع رقم البوت إلى نص قابل للحفظ
  static String encode(int index, String fileId) => '$index:$fileId';

  /// يستخرج التوكن والمعرّف الحقيقي من النص المحفوظ
  static BotPick decode(String stored) {
    final i = stored.indexOf(':');
    if (i > 0) {
      final index = int.tryParse(stored.substring(0, i));
      if (index != null && index >= 0 && index < _tokens.length) {
        return BotPick(index, _tokens[index], stored.substring(i + 1));
      }
    }
    // معرّف قديم بدون رقم: رُفع بالتوكن الأساسي
    return BotPick(-1, kTelegramBotToken, stored);
  }
}

class BotPick {
  final int index;
  final String token;
  final String fileId;

  const BotPick(this.index, this.token, [this.fileId = '']);
}
