import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'media_message.dart';
import 'mention_text.dart';
import 'text_format.dart';

/// الملصقات: كل صورة موضوعة في مجلد assets/ تصبح ملصقاً قابلاً للإرسال.
/// الرسالة التي تحمل ملصقاً تُخزَّن كنص بصيغة [[sticker:اسم_الملف]]
/// لتعمل مع قواعد Firebase الحالية دون أي تعديل.
const String kStickerPrefix = '[[sticker:';
const String kStickerSuffix = ']]';

/// حجم الملصق داخل الدردشة (صغير حتى لا يطغى على الرسائل)
const double kStickerSize = 128;

/// صور النظام داخل assets التي لا تُعرض كملصقات
const Set<String> _systemAssets = {'assets/توثيق.png'};

const List<String> _imageExt = ['.png', '.jpg', '.jpeg', '.webp', '.gif'];

/// كاش لقائمة الأصول الموجودة فعلاً في الحزمة
Future<Set<String>>? _assetKeysFuture;

Future<Set<String>> _loadAssetKeys() {
  return _assetKeysFuture ??= () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final keys = <String>{};
    for (final raw in manifest.listAssets()) {
      try {
        keys.add(Uri.decodeFull(raw));
      } catch (_) {
        keys.add(raw);
      }
    }
    return keys;
  }();
}

/// النص الذي يُرسل للملصق
String stickerMarker(String fileName) =>
    '$kStickerPrefix$fileName$kStickerSuffix';

/// إن كان النص ملصقاً يُرجع اسم الملف، وإلا null
String? stickerFileOf(String text) {
  if (!text.startsWith(kStickerPrefix) || !text.endsWith(kStickerSuffix)) {
    return null;
  }
  final name = text.substring(
      kStickerPrefix.length, text.length - kStickerSuffix.length);
  return name.isEmpty ? null : name;
}

/// قائمة الملصقات من مجلد assets (أسماء الملفات فقط).
/// تعتمد على الملفات الموجودة فعلاً في الحزمة، فلا تظهر ملفات غائبة.
Future<List<String>> loadStickerFiles() async {
  final keys = await _loadAssetKeys();
  final out = <String>[];
  for (final key in keys) {
    if (!key.startsWith('assets/')) continue;
    final file = key.substring('assets/'.length);
    // الملفات داخل مجلدات فرعية ليست ملصقات
    if (file.isEmpty || file.contains('/')) continue;
    // تجاهل الملفات المخفية مثل .DS_Store
    if (file.startsWith('.')) continue;
    // تجاهل صور النظام
    if (_systemAssets.contains(key)) continue;
    final lower = file.toLowerCase();
    if (!_imageExt.any((e) => lower.endsWith(e))) continue;
    out.add(file);
  }
  out.sort();
  return out;
}

/// محتوى الرسالة: ملصق صغير، أو نص عادي عبر MentionText
Widget messageBody(String text,
    {TextDirection? textDirection, String? scope}) {
  final media = mediaOf(text);
  if (media != null) return MediaMessage(media: media);
  final file = stickerFileOf(text);
  if (file == null) {
    return MentionText(text, textDirection: textDirection, scope: scope);
  }
  return _StickerImage(file: file);
}

/// يتحقق أولاً أن الملصق موجود قبل عرضه، وإلا يعرض أيقونة بديلة
class _StickerImage extends StatelessWidget {
  final String file;
  const _StickerImage({required this.file});

  static const Widget _placeholder =
      Icon(Icons.image_not_supported_outlined, size: 32);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Set<String>>(
      future: _loadAssetKeys(),
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox(
            width: kStickerSize,
            height: kStickerSize,
          );
        }
        final exists = snap.data?.contains('assets/$file') ?? false;
        if (!exists || _systemAssets.contains('assets/$file')) {
          return _placeholder;
        }
        return Image.asset(
          'assets/$file',
          width: kStickerSize,
          height: kStickerSize,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => _placeholder,
        );
      },
    );
  }
}

/// نص معاينة للرد أو القوائم: الملصق يظهر كـ«ملصق»
String messagePreviewText(String text) =>
    mediaPreview(text) ??
    (stickerFileOf(text) != null ? '🖼 ملصق' : stripFormatting(text));

/// يفتح لوحة الملصقات ويُرجع اسم الملف المختار
Future<String?> pickSticker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: 320,
        child: FutureBuilder<List<String>>(
          future: loadStickerFiles(),
          builder: (ctx, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final files = snap.data ?? const <String>[];
            if (files.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'لا توجد ملصقات بعد. أضف صوراً إلى مجلد assets',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: files.length,
              itemBuilder: (_, i) => InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.pop(ctx, files[i]),
                child: Image.asset(
                  'assets/${files[i]}',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) =>
                      const Icon(Icons.image_not_supported_outlined),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
