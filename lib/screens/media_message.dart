import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/media_cache.dart';
import '../services/media_config.dart';
import '../services/media_service.dart';

/// رسائل الوسائط تُخزَّن كنص حتى تعمل مع قواعد Firebase الحالية:
/// [[media:image|url]] أو [[media:video|url]] أو [[media:audio:12|url]]
final RegExp _mediaRe =
    RegExp(r'^\[\[media:(image|video|audio)(?::(\d+))?\|([^\]\s]+)\]\]$');

class MediaRef {
  final String type;
  final int seconds;
  final String url;
  const MediaRef(this.type, this.seconds, this.url);
}

MediaRef? mediaOf(String text) {
  final m = _mediaRe.firstMatch(text);
  if (m == null) return null;
  final seconds = int.tryParse(m.group(2) ?? '') ?? 0;
  return MediaRef(m.group(1)!, seconds, m.group(3)!);
}

bool isMediaText(String text) => mediaOf(text) != null;

/// نص المعاينة في الرد والتثبيت
String? mediaPreview(String text) => switch (mediaOf(text)?.type) {
      'image' => '📷 صورة',
      'video' => '🎬 فيديو',
      'audio' => '🎤 رسالة صوتية',
      _ => null,
    };

const Color _sheetColor = Color(0xFF0C1B36);
const Color _accent = Color(0xFF6CB8FF);
const MethodChannel _voice = MethodChannel('aysopp/voice');
const MethodChannel _openUrl = MethodChannel('aysopp/open_url');

/// رابط المقطع الصوتي قيد التشغيل
final ValueNotifier<String?> _playing = ValueNotifier<String?>(null);

void _bindVoice() {
  _voice.setMethodCallHandler((call) async {
    if (call.method == 'done') _playing.value = null;
  });
}

String _clock(int s) =>
    '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// محتوى رسالة الوسائط داخل الدردشة
class MediaMessage extends StatelessWidget {
  final MediaRef media;
  const MediaMessage({super.key, required this.media});

  @override
  Widget build(BuildContext context) {
    if (media.type == 'audio') return _VoiceTile(media: media);
    final video = media.type == 'video';
    final thumb = media.url;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: GestureDetector(
        onTap: () async {
          final file = await MediaCache.resolve(media.url);
          if (!context.mounted) return;
          if (file == null) {
            _snack(context, 'تعذر فتح الملف، تحقق من الاتصال');
            return;
          }
          if (video) {
            _openUrl
                .invokeMethod('open', {'url': Uri.file(file.path).toString()})
                .catchError((_) {});
            return;
          }
          Navigator.push(
            context,
            PageRouteBuilder<void>(
              pageBuilder: (_, __, ___) => _ImageViewer(file: file),
              transitionsBuilder: (_, a, __, child) =>
                  FadeTransition(opacity: a, child: child),
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 220,
            height: video ? 150 : 220,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FutureBuilder<File?>(
                  future: MediaCache.resolve(thumb),
                  builder: (_, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const ColoredBox(
                        color: Color(0xFF132544),
                        child: Center(
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: _accent)),
                      );
                    }
                    final file = snap.data;
                    if (file == null) {
                      return const ColoredBox(
                        color: Color(0xFF132544),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.broken_image_outlined,
                                  color: Colors.white54),
                              SizedBox(height: 6),
                              Text('تعذر تحميل الصورة',
                                  style: TextStyle(
                                      color: Colors.white54, fontSize: 11)),
                            ],
                          ),
                        ),
                      );
                    }
                    if (video) {
                      return const ColoredBox(color: Color(0xFF132544));
                    }
                    return Image.file(
                      file,
                      fit: BoxFit.cover,
                      cacheWidth: 660,
                      errorBuilder: (_, __, ___) => const ColoredBox(
                        color: Color(0xFF132544),
                        child: Icon(Icons.broken_image_outlined,
                            color: Colors.white54),
                      ),
                    );
                  },
                ),
                if (video)
                  const Center(
                    child: CircleAvatar(
                      backgroundColor: Color(0x99000000),
                      radius: 26,
                      child: Icon(Icons.play_arrow_rounded,
                          color: Colors.white, size: 34),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageViewer extends StatelessWidget {
  final File file;
  const _ImageViewer({required this.file});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(
        child: InteractiveViewer(maxScale: 5, child: Image.file(file)),
      ),
    );
  }
}

class _VoiceTile extends StatelessWidget {
  final MediaRef media;
  const _VoiceTile({required this.media});

  Future<void> _toggle() async {
    _bindVoice();
    try {
      if (_playing.value == media.url) {
        _playing.value = null;
        await _voice.invokeMethod('stopPlay');
        return;
      }
      final file = await MediaCache.resolve(media.url);
      if (file == null) {
        _playing.value = null;
        return;
      }
      _playing.value = media.url;
      final ok = await _voice.invokeMethod<bool>(
          'play', {'url': Uri.file(file.path).toString()});
      if (ok != true) _playing.value = null;
    } catch (_) {
      _playing.value = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF132544),
        borderRadius: BorderRadius.circular(26),
      ),
      child: ValueListenableBuilder<String?>(
        valueListenable: _playing,
        builder: (_, url, __) {
          final on = url == media.url;
          return Row(
            textDirection: TextDirection.ltr,
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: on ? 'إيقاف' : 'تشغيل',
                style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF2A6BFF)),
                color: Colors.white,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Icon(
                    on ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    key: ValueKey(on),
                  ),
                ),
                onPressed: _toggle,
              ),
              const SizedBox(width: 10),
              Icon(Icons.graphic_eq_rounded,
                  color: on ? _accent : Colors.white38, size: 30),
              const SizedBox(width: 10),
              Text(_clock(media.seconds),
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          );
        },
      ),
    );
  }
}

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// يفتح قائمة المرفقات، يرفع الملف، ويعيد نص الرسالة (أو null)
Future<String?> pickMediaMessage(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: _sheetColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      Widget item(String id, IconData icon, String label) => Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: null, // معطّل: الرفع قريباً
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(0xFF132544),
                      child: Icon(icon, color: Colors.white24),
                    ),
                    const SizedBox(height: 8),
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 12)),
                    const SizedBox(height: 2),
                    const Text('قريبا',
                        style: TextStyle(
                            color: Colors.amber,
                            fontSize: 11,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              item('photo', Icons.image_rounded, 'صورة'),
              item('camera', Icons.photo_camera_rounded, 'كاميرا'),
              item('video', Icons.videocam_rounded, 'فيديو'),
              item('voice', Icons.mic_rounded, 'صوت'),
            ],
          ),
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return null;

  String? path;
  var seconds = 0;
  try {
    if (choice == 'voice') {
      final rec = await showModalBottomSheet<Map<dynamic, dynamic>>(
        context: context,
        backgroundColor: _sheetColor,
        isDismissible: false,
        enableDrag: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => const _RecorderSheet(),
      );
      path = rec?['path'] as String?;
      seconds = (((rec?['ms'] as int?) ?? 0) / 1000).ceil();
    } else if (choice == 'video') {
      final x = await ImagePicker().pickVideo(
          source: ImageSource.gallery,
          maxDuration: const Duration(minutes: 3));
      path = x?.path;
    } else {
      final x = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      path = x?.path;
    }
  } catch (_) {
    if (context.mounted) _snack(context, 'تعذر فتح الملف أو الكاميرا');
    return null;
  }
  if (path == null || !context.mounted) return null;

  final kind = choice == 'voice'
      ? MediaKind.audio
      : (choice == 'video' ? MediaKind.video : MediaKind.image);
  final progress = ValueNotifier<double>(0);
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: _sheetColor,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, __) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('جارٍ الرفع...',
                  style: TextStyle(color: Colors.white)),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: v >= 1 ? null : v,
                color: _accent,
                borderRadius: BorderRadius.circular(6),
              ),
            ],
          ),
        ),
      ),
    ),
  ));

  MediaUploadResult? result;
  String? error;
  try {
    result = await MediaService.instance.upload(
      File(path),
      kind: kind,
      onProgress: (p) => progress.value = p,
    );
  } on MediaException catch (e) {
    error = e.message;
  } catch (_) {
    error = 'فشل الرفع';
  }
  navigator.pop();
  if (result != null) await MediaCache.put(result.url, File(path));
  if (choice == 'voice') {
    File(path).delete().then((_) {}, onError: (_) {});
  }
  if (result == null) {
    if (context.mounted) _snack(context, error ?? 'فشل الرفع');
    return null;
  }
  final type = kind.name;
  final extra = kind == MediaKind.audio ? ':$seconds' : '';
  return '[[media:$type$extra|${result.url}]]';
}

/// لوحة التسجيل: تبدأ التسجيل فور فتحها
class _RecorderSheet extends StatefulWidget {
  const _RecorderSheet();

  @override
  State<_RecorderSheet> createState() => _RecorderSheetState();
}

class _RecorderSheetState extends State<_RecorderSheet> {
  static const int _maxSeconds = 300;
  Timer? _timer;
  int _seconds = 0;
  bool _recording = false;
  bool _done = false;
  String _hint = 'جارٍ التحضير...';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _bindVoice();
    _playing.value = null;
    String? state;
    try {
      state = await _voice.invokeMethod<String>('start');
    } catch (_) {}
    if (!mounted) {
      _voice.invokeMethod('cancel').catchError((_) {});
      return;
    }
    if (state != 'ok') {
      setState(() => _hint = state == 'permission'
          ? 'اسمح باستخدام الميكروفون ثم أعد المحاولة'
          : 'تعذر بدء التسجيل');
      return;
    }
    setState(() {
      _recording = true;
      _hint = 'جارٍ التسجيل';
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _seconds++);
      if (_seconds >= _maxSeconds) _finish();
    });
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    Map<dynamic, dynamic>? rec;
    try {
      rec = await _voice.invokeMapMethod<dynamic, dynamic>('stop');
    } catch (_) {}
    if (mounted) Navigator.pop(context, rec);
  }

  @override
  void dispose() {
    _timer?.cancel();
    // إغلاق بدون إرسال: نلغي التسجيل
    if (!_done) _voice.invokeMethod('cancel').catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: _recording && _seconds.isOdd ? 1.12 : 1,
              duration: const Duration(milliseconds: 600),
              child: CircleAvatar(
                radius: 34,
                backgroundColor: _recording
                    ? Colors.redAccent
                    : const Color(0xFF132544),
                child: const Icon(Icons.mic_rounded,
                    color: Colors.white, size: 34),
              ),
            ),
            const SizedBox(height: 12),
            Text(_clock(_seconds),
                style: const TextStyle(color: Colors.white, fontSize: 22)),
            const SizedBox(height: 4),
            Text(_hint,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('إلغاء'),
                ),
                FilledButton.icon(
                  onPressed: _recording ? _finish : null,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('إرسال'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
