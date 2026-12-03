import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'user_profile_screen.dart';

// يلتقط @username (أحرف إنجليزية وأرقام و _ فقط، مثل شروط اسم المستخدم)
final RegExp _mentionPattern = RegExp(r'@([A-Za-z0-9_]+)');

/// نص يحوّل أي @username إلى رابط أزرق، وعند الضغط عليه يفتح حساب المستخدم.
/// يُستخدم بدل Text في الرسائل والإشعارات والملاحظات.
class MentionText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextDirection? textDirection;
  final TextAlign? textAlign;

  const MentionText(
    this.text, {
    super.key,
    this.style,
    this.textDirection,
    this.textAlign,
  });

  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  // يبحث عن uid صاحب الاسم ثم يفتح حسابه
  Future<void> _open(String username) async {
    try {
      final snap = await FirebaseDatabase.instance
          .ref('usernames/${username.toLowerCase()}')
          .get();
      if (!mounted) return;
      final uid = snap.value;
      if (uid is String && uid.isNotEmpty) {
        openUserProfile(context, uid);
      } else {
        _toast('لا يوجد مستخدم بهذا الاسم');
      }
    } catch (_) {
      if (mounted) _toast('تعذر فتح الحساب');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();

    final text = widget.text;
    if (!text.contains('@')) {
      return Text(
        text,
        style: widget.style,
        textDirection: widget.textDirection,
        textAlign: widget.textAlign,
      );
    }

    // أزرق فاتح فوق الخلفيات الداكنة (نص فاتح)، وأزرق أغمق فوق الفاتحة
    final textColor = widget.style?.color ??
        DefaultTextStyle.of(context).style.color ??
        (Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : Colors.black);
    final onDark = textColor.computeLuminance() > 0.5;
    final linkColor =
        onDark ? const Color(0xFF6CB8FF) : const Color(0xFF1565C0);

    final spans = <InlineSpan>[];
    int last = 0;
    for (final m in _mentionPattern.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      final username = m.group(1)!;
      final recognizer = TapGestureRecognizer()..onTap = () => _open(username);
      _recognizers.add(recognizer);
      spans.add(TextSpan(
        text: m.group(0),
        style: TextStyle(color: linkColor, fontWeight: FontWeight.w600),
        recognizer: recognizer,
      ));
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }

    return Text.rich(
      TextSpan(style: widget.style, children: spans),
      textDirection: widget.textDirection,
      textAlign: widget.textAlign,
    );
  }
}
