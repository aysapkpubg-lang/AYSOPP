import 'dart:io';
import 'dart:math';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'blomp_uploader.dart';
import 'mivo_firebase.dart';

class MivoPublishException implements Exception {
  const MivoPublishException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// نشر فيديو في ميفو: رفع الملف إلى Blomp ثم كتابة بياناته في mivo_videos.
/// يستخدم قاعدة بيانات ميفو فقط، ولا يلمس حساب الدردشات أو قاعدته.
class MivoPublisher {
  MivoPublisher._();

  /// الحد الأقصى لمدة الفيديو بالثواني.
  static const int maxSeconds = 60;

  static const _compressChannel = MethodChannel('aysopp/video_compress');

  /// يضغط الفيديو إلى 720 في الضلع الأقصر (عبر كود Android الأصلي).
  /// إذا كان الفيديو بجودة 720 أو أقل يعود الملف نفسه دون ضغط.
  static Future<File> _compressTo720(
    File file,
    void Function(double fraction)? onProgress,
  ) async {
    final tmp = await getTemporaryDirectory();
    final output =
        '${tmp.path}/mivo_720_${DateTime.now().microsecondsSinceEpoch}.mp4';
    _compressChannel.setMethodCallHandler((call) async {
      if (call.method == 'progress' && onProgress != null) {
        onProgress((call.arguments as num).toDouble());
      }
    });
    try {
      final path = await _compressChannel.invokeMethod<String>(
        'compress',
        {'path': file.path, 'output': output},
      );
      if (path == null || path.isEmpty) {
        throw const MivoPublishException('تعذر ضغط الفيديو');
      }
      return File(path);
    } on PlatformException {
      throw const MivoPublishException('تعذر ضغط الفيديو');
    } finally {
      _compressChannel.setMethodCallHandler(null);
    }
  }

  /// يرفع الفيديو ويحفظه، ويعيد معرّف الفيديو الجديد.
  static Future<String> publish({
    required File file,
    required String title,
    required String description,
    required List<String> hashtags,
    required int durationMs,
    void Function(double fraction)? onProgress,
    void Function(double fraction)? onCompressProgress,
  }) async {
    await MivoFirebase.init();
    final uid = MivoFirebase.currentUid;
    if (uid == null || uid.isEmpty) {
      throw const MivoPublishException('سجّل الدخول إلى ميفو أولاً');
    }

    final ref = MivoFirebase.db!.ref('mivo_videos').push();
    final id = ref.key;
    if (id == null) {
      throw const MivoPublishException('تعذر إنشاء معرّف الفيديو');
    }
    final videoKey = 'mivo/videos/$uid/$id.mp4';

    final compressed = await _compressTo720(file, onCompressProgress);
    final bytes = await compressed.readAsBytes();
    try {
      await BlompUploader.upload(
        key: videoKey,
        bytes: bytes,
        contentType: 'video/mp4',
        onProgress: onProgress,
      );
    } on BlompException catch (e) {
      throw MivoPublishException('فشل رفع الفيديو (${e.statusCode})');
    } finally {
      // الملف المضغوط مؤقت: يُحذف سواء نجح الرفع أو فشل
      if (compressed.path != file.path) {
        try {
          await compressed.delete();
        } catch (_) {}
      }
    }


    // غلاف الفيديو: لحظة عشوائية من الفيديو، ولا تتجاوز آخر ثانية منه
    final maxCover = durationMs > 1000 ? durationMs - 1000 : 0;
    final coverMs = maxCover > 0 ? Random().nextInt(maxCover) : 0;

    await ref.set({
      'ownerId': uid,
      'title': title,
      'description': description,
      'hashtags': hashtags,
      'videoKey': videoKey,
      'coverMs': coverMs,
      'createdAt': ServerValue.timestamp,
    });
    // فهرس فيديوهات الحساب، ويقرأه تبويب الفيديوهات في صفحة المستخدم
    await MivoFirebase.db!.ref('mivo_user_videos/$uid/$id').set(true);
    return id;
  }

  /// يستخرج الهاشتاجات من النص، ويدعم الحروف العربية.
  /// "#رحلة #flutter" تصبح ['رحلة', 'flutter'].
  static List<String> parseHashtags(String text) {
    final matches = RegExp(r'#([\p{L}\p{N}_]+)', unicode: true).allMatches(text);
    final tags = <String>{for (final m in matches) m.group(1)!};
    return tags.toList();
  }
}
