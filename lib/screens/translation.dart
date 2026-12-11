import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// رمز لغة الجهاز (مثل ar أو en) هو لغة الترجمة الافتراضية
String deviceLanguageCode() =>
    ui.PlatformDispatcher.instance.locale.languageCode;

/// يترجم النص إلى لغة الجهاز ويكتشف لغة المصدر تلقائياً.
/// يرمي استثناءً عند الفشل حتى تعرض الواجهة زر إعادة المحاولة.
Future<String> translateText(String text, {String? target}) async {
  final tl = target ?? deviceLanguageCode();
  final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
    'client': 'gtx',
    'sl': 'auto',
    'tl': tl,
    'dt': 't',
    'q': text,
  });
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 15));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final data = jsonDecode(body) as List;
    final segments = data[0] as List;
    final buf = StringBuffer();
    for (final s in segments) {
      if (s is List && s.isNotEmpty && s[0] is String) buf.write(s[0]);
    }
    final out = buf.toString().trim();
    if (out.isEmpty) throw Exception('empty translation');
    return out;
  } finally {
    client.close(force: true);
  }
}

enum TranslationStatus { loading, done, error }

/// حالة ترجمة رسالة واحدة: هل البطاقة مفتوحة، وما الذي تعرضه
class TranslationState {
  TranslationStatus status;
  String? text;
  bool open;

  TranslationState({
    required this.status,
    this.text,
    this.open = true,
  });
}

/// مفتاح الترجمة: معرّف الرسالة مع نصها، فتُعاد الترجمة تلقائياً إذا عُدّلت الرسالة
String translationKey(Map<String, dynamic> m) =>
    '${m['id']}|${m['text'] ?? ''}';

/// بطاقة الترجمة: تظهر تحت نص الرسالة الأصلي، فلا يُستبدل النص
class TranslationCard extends StatelessWidget {
  final TranslationState state;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  const TranslationCard({
    super.key,
    required this.state,
    required this.onRetry,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    const muted = Colors.white70;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.translate_rounded, size: 14, color: muted),
              const SizedBox(width: 6),
              const Text(
                'الترجمة',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: muted),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onClose,
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 16, color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          switch (state.status) {
            TranslationStatus.loading => const Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('جارٍ الترجمة...',
                      style: TextStyle(fontSize: 13, color: muted)),
                ],
              ),
            TranslationStatus.done => Text(
                state.text ?? '',
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
            TranslationStatus.error => Row(
                children: [
                  const Expanded(
                    child: Text(
                      'تعذّر الترجمة، تحقّق من الاتصال',
                      style: TextStyle(fontSize: 13, color: Color(0xFFFF8A80)),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onRetry,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
          },
        ],
      ),
    );
  }
}
