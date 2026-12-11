import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'media_config.dart';
import 'telegram_bots.dart';
import 'telegram_secrets.dart';

/// خطأ بنص عربي مفهوم يُعرض للمستخدم
class MediaException implements Exception {
  final String message;
  const MediaException(this.message);

  @override
  String toString() => message;
}

/// نتيجة رفع ملف ناجح
class MediaUploadResult {
  /// معرّف الملف في Telegram (file_id)
  final String id;

  /// يساوي المعرّف: الرابط ينتهي، لذلك نخزن المعرّف ونحمّل الملف عند الحاجة
  final String url;
  final MediaKind kind;
  final int size;

  const MediaUploadResult({
    required this.id,
    required this.url,
    required this.kind,
    required this.size,
  });
}

/// خدمة رفع الوسائط عبر Telegram.
class MediaService {
  MediaService._();
  static final MediaService instance = MediaService._();

  /// الحد الأعلى لتنزيل الملف عبر Bot API. أي ملف أكبر لا يمكن عرضه، فنرفضه قبل الرفع
  static const int _telegramDownloadLimit = 20 * 1024 * 1024;

  static const Map<MediaKind, List<String>> _extensions = {
    MediaKind.image: ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'],
    MediaKind.video: ['mp4', 'mov', 'webm', 'mkv', '3gp'],
    MediaKind.audio: ['m4a', 'aac', 'mp3', 'wav', 'ogg', 'opus', 'amr'],
  };

  /// يحدد نوع الوسائط من امتداد الملف، والافتراضي ملف عام
  static MediaKind kindForPath(String path) {
    final ext = _extOf(path);
    for (final entry in _extensions.entries) {
      if (entry.value.contains(ext)) return entry.key;
    }
    return MediaKind.file;
  }

  /// رفع ملف إلى Telegram: صورة (sendPhoto) أو فيديو (sendVideo) أو صوت.
  /// الصوت بصيغة m4a/mp3 يُرسل كملف صوتي، وبصيغة ogg/opus كرسالة صوتية.
  Future<MediaUploadResult> upload(
    File file, {
    MediaKind? kind,
    void Function(double progress)? onProgress,
  }) async {
    if (FirebaseAuth.instance.currentUser == null) {
      throw const MediaException('يجب تسجيل الدخول أولاً');
    }
    final k = kind ?? kindForPath(file.path);
    final size = await file.length();

    final String method;
    final String field;
    final String resultKey;
    switch (k) {
      case MediaKind.image:
        if (size > MediaConfig.maxImageBytes) {
          throw const MediaException('حجم الصورة كبير جداً');
        }
        method = 'sendPhoto';
        field = 'photo';
        resultKey = 'photo';
      case MediaKind.video:
        if (size > _telegramDownloadLimit) {
          throw const MediaException('حجم الفيديو يتجاوز 20 ميغابايت');
        }
        method = 'sendVideo';
        field = 'video';
        resultKey = 'video';
      case MediaKind.audio:
        if (size > _telegramDownloadLimit) {
          throw const MediaException('حجم الصوت يتجاوز 20 ميغابايت');
        }
        final ext = _extOf(file.path);
        final isVoice = ext == 'ogg' || ext == 'opus';
        method = isVoice ? 'sendVoice' : 'sendAudio';
        field = isVoice ? 'voice' : 'audio';
        resultKey = field;
      case MediaKind.file:
        throw const MediaException('نوع الملف غير مدعوم');
    }

    onProgress?.call(0);
    final pick = TelegramBots.next();
    final request = http.MultipartRequest(
      'POST',
      Uri.https('api.telegram.org', '/bot${pick.token}/$method'),
    )
      ..fields['chat_id'] = kTelegramChatId
      ..files.add(await http.MultipartFile.fromPath(field, file.path));

    final streamed = await request.send().timeout(MediaConfig.timeout);
    final body = jsonDecode(await streamed.stream.bytesToString())
        as Map<String, dynamic>;
    if (body['ok'] != true) {
      throw MediaException(body['description']?.toString() ?? 'فشل الرفع');
    }

    final result = body['result'] as Map<String, dynamic>;
    final String fileId;
    if (k == MediaKind.image) {
      // Telegram يرجع عدة أحجام للصورة، والأخير هو الأكبر
      final photos = result[resultKey] as List;
      fileId = (photos.last as Map)['file_id'] as String;
    } else {
      fileId = (result[resultKey] as Map)['file_id'] as String;
    }
    onProgress?.call(1);

    final stored = TelegramBots.encode(pick.index, fileId);
    return MediaUploadResult(id: stored, url: stored, kind: k, size: size);
  }

  static String _extOf(String path) {
    final i = path.lastIndexOf('.');
    return i < 0 ? '' : path.substring(i + 1).toLowerCase();
  }
}
