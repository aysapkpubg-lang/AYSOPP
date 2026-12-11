import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// تنسيق الرسائل: *عريض*  _مائل_  `كود`  ```كود متعدد الأسطر```  ||مخفي||
/// الرموز تبقى في النص المحفوظ، وتُحوَّل إلى تنسيق عند العرض فقط
final RegExp _token = RegExp(
  r'```([\s\S]+?)```' // 1 كود متعدد الأسطر
  r'|`([^`\n]+)`' // 2 كود
  r'|((?:https?://|www\.)[^\s]+)' // 3 رابط: يبقى كما هو
  r'|@([A-Za-z0-9_]+)' // 4 إشارة لمستخدم
  r'|(?<![\p{L}\p{N}_*])\*\*(?!\s)([^\n]+?)(?<!\s)\*\*(?![\p{L}\p{N}_*])' // 5
  r'|(?<![\p{L}\p{N}_*])\*(?![\s*])([^*\n]+?)(?<![\s*])\*(?![\p{L}\p{N}_*])' // 6
  r'|(?<![\p{L}\p{N}_])_(?![\s_])([^\n]+?)(?<![\s_])_(?![\p{L}\p{N}_])' // 7
  r'|\|\|(?!\s)([\s\S]+?)(?<!\s)\|\|', // 8 نص مخفي (قد يمتد على عدة أسطر)
  unicode: true,
);

/// هل قد يحتوي النص على تنسيق أو إشارة؟
bool hasRichMarkers(String text) =>
    text.contains('@') ||
    text.contains('*') ||
    text.contains('_') ||
    text.contains('`') ||
    text.contains('|');

/// هل في النص جزء مخفي؟ الرسائل المخفية لا يمكن الرد عليها
bool hasSpoiler(String text) {
  if (!text.contains('||')) return false;
  return _token.allMatches(text).any((m) => m.group(8) != null);
}

/// التنسيق المختار قبل الإرسال. حقل الكتابة يبقى نظيفاً بلا رموز،
/// وتُضاف الرموز إلى نص الرسالة وقت الإرسال فقط
class ComposerFormat extends ChangeNotifier {
  static const bold = '*';
  static const italic = '_';
  static const code = '`';
  static const hidden = '||';

  final Set<String> _active = {};

  bool isOn(String mark) => _active.contains(mark);

  void toggle(String mark) {
    if (!_active.remove(mark)) _active.add(mark);
    notifyListeners();
  }

  void clear() {
    if (_active.isEmpty) return;
    _active.clear();
    notifyListeners();
  }

  /// يُظهر التنسيق المختار على النص أثناء الكتابة بدل الرموز
  TextStyle styleOn(TextStyle base) => base.copyWith(
        fontWeight: isOn(bold) ? FontWeight.w900 : null,
        fontStyle: isOn(italic) ? FontStyle.italic : null,
        fontFamily: isOn(code) ? 'monospace' : null,
      );

  // الأبعد أولاً: مخفي ثم مائل ثم عريض ثم كود
  String _wrapLine(String line) {
    final t = line.trim();
    if (t.isEmpty) return line;
    final at = line.indexOf(t);
    var out = t;
    if (isOn(code)) out = '`$out`';
    if (isOn(bold)) out = '*$out*';
    if (isOn(italic)) out = '_${out}_';
    return '${line.substring(0, at)}$out${line.substring(at + t.length)}';
  }

  /// النص بعد إضافة رموز التنسيق المختار (كل سطر على حدة)
  String wrap(String text) {
    if (_active.isEmpty || text.trim().isEmpty) return text;
    var out = text.split('\n').map(_wrapLine).join('\n');
    if (isOn(hidden)) out = '||$out||';
    return out;
  }
}

/// يحوّل النص إلى أجزاء منسّقة. [mention] يبني رابط @username
/// [interactive] = false يعرض النص المخفي كنص عادي (للمعاينات)
List<InlineSpan> formattedSpans(
  String text, {
  required Color codeBackground,
  required InlineSpan Function(String username) mention,
  TextStyle? style,
  bool interactive = true,
  String? scope,
  List<int>? spoilerCounter,
}) {
  final spans = <InlineSpan>[];
  var last = 0;
  // ترقيم المخفيات داخل الرسالة الواحدة لتحديد حالة كشف كل واحد
  final counter = spoilerCounter ?? <int>[0];

  List<InlineSpan> inner(String value) => formattedSpans(value,
      codeBackground: codeBackground,
      mention: mention,
      style: style,
      interactive: interactive,
      scope: scope,
      spoilerCounter: counter);

  for (final m in _token.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start)));
    }
    final code = m.group(1) ?? m.group(2);
    final bold = m.group(5) ?? m.group(6);
    if (code != null) {
      spans.add(TextSpan(
        text: code,
        style: TextStyle(
            fontFamily: 'monospace', backgroundColor: codeBackground),
      ));
    } else if (m.group(4) != null) {
      spans.add(mention(m.group(4)!));
    } else if (bold != null) {
      spans.add(TextSpan(
        style: const TextStyle(fontWeight: FontWeight.w900),
        children: inner(bold),
      ));
    } else if (m.group(7) != null) {
      spans.add(TextSpan(
        style: const TextStyle(fontStyle: FontStyle.italic),
        children: inner(m.group(7)!),
      ));
    } else if (m.group(8) != null) {
      if (interactive) {
        final index = counter[0]++;
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SpoilerText(
            spans: inner(m.group(8)!),
            style: style,
            storageKey: scope == null ? null : 'spoiler_${scope}_$index',
          ),
        ));
      } else {
        spans.add(TextSpan(children: inner(m.group(8)!)));
      }
    } else {
      spans.add(TextSpan(text: m.group(0)));
    }
    last = m.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last)));
  }
  return spans;
}

/// النص بدون رموز التنسيق، للمعاينات المختصرة
String stripFormatting(String text) {
  if (!hasRichMarkers(text)) return text;
  return TextSpan(
    children: formattedSpans(
      text,
      codeBackground: Colors.transparent,
      mention: (u) => TextSpan(text: '@$u'),
      interactive: false,
    ),
  ).toPlainText();
}

/// نص مخفي لمرة واحدة: يظهر مموّهاً، ويُكشف في نافذة منبثقة عند الضغط عليه.
/// بعد الكشف يُسجَّل في التخزين الآمن ولا يظهر مرة أخرى على هذا الجهاز.
class SpoilerText extends StatefulWidget {
  const SpoilerText({
    super.key,
    required this.spans,
    this.style,
    this.storageKey,
  });

  final List<InlineSpan> spans;
  final TextStyle? style;

  /// مفتاح حفظ حالة الكشف. بدونه لا تُحفظ الحالة
  final String? storageKey;

  @override
  State<SpoilerText> createState() => _SpoilerTextState();
}

class _SpoilerTextState extends State<SpoilerText> {
  static const _storage = FlutterSecureStorage();

  /// null = لم تُقرأ الحالة بعد
  bool? _seen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final key = widget.storageKey;
    var seen = false;
    if (key != null) {
      try {
        seen = (await _storage.read(key: key)) == '1';
      } catch (_) {
        seen = false;
      }
    }
    if (mounted) setState(() => _seen = seen);
  }

  Future<void> _reveal() async {
    if (_seen != false) return;
    final key = widget.storageKey;
    // يُسجَّل الكشف قبل فتح النافذة حتى لا يُفتح المحتوى مرتين بضغطتين سريعتين
    setState(() => _seen = true);
    if (key != null) {
      try {
        await _storage.write(key: key, value: '1');
      } catch (_) {}
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF132544),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Text.rich(
          TextSpan(
            style: (widget.style ?? const TextStyle(fontSize: 16))
                .copyWith(color: Colors.white),
            children: widget.spans,
          ),
          textDirection: TextDirection.rtl,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق',
                style: TextStyle(color: Color(0xFF6CB8FF))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_seen == true) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_off_rounded, size: 13, color: Colors.white54),
            SizedBox(width: 4),
            Text(
              'رسالة مخفية تم كشفها',
              style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Colors.white54),
            ),
          ],
        ),
      );
    }
    return GestureDetector(
      onTap: _reveal,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: Text.rich(TextSpan(style: widget.style, children: widget.spans)),
        ),
      ),
    );
  }
}

/// أزرار التنسيق فوق حقل الكتابة، تظهر بزر «Aa».
/// الزر يختار التنسيق للرسالة كلها بلا إدخال أي رموز في حقل الكتابة
class FormatBar extends StatelessWidget {
  const FormatBar({
    super.key,
    required this.format,
    required this.open,
  });

  final ComposerFormat format;
  final bool open;


  Widget _button(String tooltip, IconData icon, String mark) {
    final on = format.isOn(mark);
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, color: on ? const Color(0xFF6CB8FF) : Colors.white),
      style: IconButton.styleFrom(
        backgroundColor:
            on ? const Color(0xFF6CB8FF).withValues(alpha: 0.18) : null,
      ),
      onPressed: () => format.toggle(mark),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: open
          ? Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Material(
                color: const Color(0xFF132544),
                borderRadius: BorderRadius.circular(18),
                child: ListenableBuilder(
                  listenable: format,
                  builder: (context, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _button('عريض', Icons.format_bold_rounded,
                          ComposerFormat.bold),
                      _button('مائل', Icons.format_italic_rounded,
                          ComposerFormat.italic),
                      _button('كود', Icons.code_rounded, ComposerFormat.code),
                      _button('مخفي', Icons.visibility_off_rounded,
                          ComposerFormat.hidden),
                    ],
                  ),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}
