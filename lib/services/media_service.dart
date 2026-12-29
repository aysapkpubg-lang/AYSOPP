import 'dart:io';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';

import 'chat_blomp.dart';
import 'media_config.dart';

/// خطأ بنص عربي مفهوم يُعرض للمستخدم
class MediaException implements Exception {
  final String message;
  const MediaException(this.message);

  @override
  String toString() => message;
}

/// نتيجة رفع ملف ناجح
class MediaUploadResult {
  /// مفتاح الملف في Blomp (مثل chat/123_abc.jpg)
  final String id;

  /// يساوي المعرّف: نخزن المفتاح ونوقّع رابط التحميل عند الحاجة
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

/// خدمة رفع وسائط الدردشات على Blomp (bucket الدردشات فقط).
class MediaService {
  MediaService._();
  static final MediaService instance = MediaService._();

  static final Random _random = Random();

  static const Map<MediaKind, List<String>> _extensions = {
    MediaKind.image: ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'],
    MediaKind.video: ['mp4', 'mov', 'webm', 'mkv', '3gp'],
    MediaKind.audio: ['m4a', 'aac', 'mp3', 'wav', 'ogg', 'opus', 'amr'],
  };

  static const Map<String, String> _contentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    'mkv': 'video/x-matroska',
    '3gp': 'video/3gpp',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'mp3': 'audio/mpeg',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'opus': 'audio/ogg',
    'amr': 'audio/amr',
  };

  /// يحدد نوع الوسائط من امتداد الملف، والافتراضي ملف عام
  static MediaKind kindForPath(String path) {
    final ext = _extOf(path);
    for (final entry in _extensions.entries) {
      if (entry.value.contains(ext)) return entry.key;
    }
    return MediaKind.file;
  }

  /// رفع ملف إلى Blomp داخل مسار الدردشات.
  Future<MediaUploadResult> upload(
    File file, {
    MediaKind? kind,
    void Function(double progress)? onProgress,
  }) async {
    if (FirebaseAuth.instance.currentUser == null) {
      throw const MediaException('يجب تسجيل الدخول أولاً');
    }
    final k = kind ?? kindForPath(file.path);
    final ext = _extOf(file.path);
    final size = await file.length();

    final int limit;
    final String tooBig;
    switch (k) {
      case MediaKind.image:
        limit = MediaConfig.maxImageBytes;
        tooBig = 'حجم الصورة كبير جداً';
      case MediaKind.video:
        limit = MediaConfig.maxVideoBytes;
        tooBig = 'حجم الفيديو كبير جداً';
      case MediaKind.audio:
        limit = MediaConfig.maxAudioBytes;
        tooBig = 'حجم الصوت كبير جداً';
      case MediaKind.file:
        throw const MediaException('نوع الملف غير مدعوم');
    }
    if (size > limit) throw MediaException(tooBig);

    onProgress?.call(0);
    final key = '${ChatBlomp.prefix}'
        '${DateTime.now().millisecondsSinceEpoch}_'
        '${_random.nextInt(1 << 32).toRadixString(16)}'
        '${ext.isEmpty ? '' : '.$ext'}';

    await ChatBlomp.upload(
      key: key,
      bytes: await file.readAsBytes(),
      contentType: _contentTypes[ext] ?? 'application/octet-stream',
      onProgress: onProgress,
    );
    onProgress?.call(1);

    return MediaUploadResult(id: key, url: key, kind: k, size: size);
  }

  static String _extOf(String path) {
    final i = path.lastIndexOf('.');
    return i < 0 ? '' : path.substring(i + 1).toLowerCase();
  }
}
