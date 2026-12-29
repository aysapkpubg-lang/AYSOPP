import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'chat_blomp.dart';
import 'telegram_bots.dart';

/// تخزين دائم للوسائط على الجهاز (صور وفيديو وصوت).
/// أول عرض للملف يحمّله من Blomp (أو Telegram للملفات القديمة)، ثم يُعرض من الجهاز.
class MediaCache {
  MediaCache._();

  static const String _ext = '.media';

  static Directory? _dir;

  /// نتائج التحميل في الذاكرة، فلا يُنشأ Future جديد عند كل إعادة رسم
  static final Map<String, Future<File?>> _memo = {};

  static Future<Directory> _root() async {
    final cached = _dir;
    if (cached != null) return cached;
    // مجلد دائم: لا يحذفه نظام Android عند ضغط المساحة، فلا يُعاد التحميل
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/aysopp_media');
    if (!await d.exists()) await d.create(recursive: true);
    _dir = d;
    return d;
  }

  static String _safe(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// يعيد الملف المحلي، أو null إن تعذر تحميله (تُعاد المحاولة لاحقاً)
  static Future<File?> resolve(String fileId) {
    final memo = _memo[fileId];
    if (memo != null) return memo;
    final future = () async {
      try {
        return await _resolve(fileId);
      } catch (_) {
        return null;
      }
    }();
    _memo[fileId] = future;
    future.then((file) {
      // فشل التحميل: لا نحتفظ بالنتيجة حتى تُعاد المحاولة
      if (file == null) _memo.remove(fileId);
    });
    return future;
  }

  static Future<File?> _resolve(String fileId) async {
    final dir = await _root();
    final file = File('${dir.path}/${_safe(fileId)}$_ext');

    if (await file.exists()) return file;

    final List<int> bytes;
    if (ChatBlomp.isChatKey(fileId)) {
      // ملف جديد على Blomp: رابط موقّع مؤقت
      final url = await ChatBlomp.presignGet(fileId);
      final res = await http.get(Uri.parse(url));
      if (res.statusCode != 200) return null;
      bytes = res.bodyBytes;
    } else {
      // ملف قديم رُفع على Telegram
      final pick = TelegramBots.decode(fileId);
      final path = await _filePath(pick);
      if (path == null) return null;
      final res = await http.get(Uri.parse(
          'https://api.telegram.org/file/bot${pick.token}/$path'));
      if (res.statusCode != 200) return null;
      bytes = res.bodyBytes;
    }

    // نكتب في ملف مؤقت ثم نعيد تسميته، فلا يبقى ملف ناقص محفوظاً للأبد
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    return part.rename(file.path);
  }

  /// يحفظ ملفاً رفعه المستخدم بنفسه، فلا يُحمَّل من جديد عند عرضه
  static Future<void> put(String fileId, File source) async {
    try {
      final dir = await _root();
      final path = '${dir.path}/${_safe(fileId)}$_ext';
      final part = await source.copy('$path.part');
      await part.rename(path);
    } catch (_) {
      // عند الفشل يُحمَّل الملف من الخادم كالمعتاد
    }
  }

  static Future<String?> _filePath(BotPick pick) async {
    final uri = Uri.https(
      'api.telegram.org',
      '/bot${pick.token}/getFile',
      {'file_id': pick.fileId},
    );
    final res = await http.get(uri);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (body['ok'] != true) return null;
    return (body['result'] as Map)['file_path'] as String?;
  }
}
