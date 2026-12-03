import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const MethodChannel _urlChannel = MethodChannel('aysopp/open_url');

final RegExp _urlPattern =
    RegExp(r'((?:https?:\/\/|www\.)[^\s]+)', caseSensitive: false);

/// يفتح الرابط في المتصفح الافتراضي للهاتف (عبر MainActivity)
Future<void> openExternalLink(String url) async {
  try {
    await _urlChannel.invokeMethod('open', {'url': url});
  } catch (_) {}
}

/// نص يُبرز الروابط باللون الأزرق ويجعلها قابلة للضغط
Widget linkifiedText(String text, {TextStyle? style, int? maxLines}) {
  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in _urlPattern.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start)));
    }
    var raw = m.group(0)!;
    // إزالة علامات الترقيم في آخر الرابط (مثل النقطة أو الفاصلة)
    while (raw.isNotEmpty && '.,;:!?)"»'.contains(raw[raw.length - 1])) {
      raw = raw.substring(0, raw.length - 1);
    }
    final url = raw.startsWith('www.') ? 'https://$raw' : raw;
    spans.add(TextSpan(
      text: raw,
      style: const TextStyle(
        color: Color(0xFF64B5F6),
        decoration: TextDecoration.underline,
      ),
      recognizer: TapGestureRecognizer()
        ..onTap = () => openExternalLink(url),
    ));
    last = m.start + raw.length;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last)));
  }
  return Text.rich(
    TextSpan(style: style, children: spans),
    maxLines: maxLines,
  );
}
