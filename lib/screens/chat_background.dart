import 'package:flutter/material.dart';

import 'chat_text_scale.dart';

/// خلفية الدردشات والجروبات: مرسومة بالكود (تدرج كحلي هادئ وتوهج خفيف ونقش باهت)
/// حتى تبقى الرسائل هي الأوضح على الشاشة
class ChatBackground extends StatelessWidget {
  final Widget child;

  const ChatBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // لا يُعاد رسمها مع تمرير الرسائل أو الكتابة
        const _DefaultChatLayer(),
        ChatTextScaleScope(child: child),
      ],
    );
  }
}

class _DefaultChatLayer extends StatelessWidget {
  const _DefaultChatLayer();

  @override
  Widget build(BuildContext context) {
    return const RepaintBoundary(
      child: CustomPaint(painter: _PrivateChatPainter()),
    );
  }
}

class _PrivateChatPainter extends CustomPainter {
  const _PrivateChatPainter();

  static const List<IconData> _icons = [
    Icons.chat_bubble_outline_rounded,
    Icons.favorite_border_rounded,
    Icons.send_outlined,
    Icons.star_border_rounded,
    Icons.sentiment_satisfied_alt_rounded,
    Icons.lock_outline_rounded,
    Icons.image_outlined,
  ];

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C1B36), Color(0xFF081226), Color(0xFF050A16)],
        ).createShader(rect),
    );

    _glow(canvas, Offset(size.width, size.height * 0.12), size.width * 0.85,
        const Color(0x332A6BFF));
    _glow(canvas, Offset(0, size.height * 0.78), size.width * 0.9,
        const Color(0x266C4DFF));

    // أيقونة واحدة تُجهّز مرة ثم تُرسم في كل مواضعها
    final painters = [
      for (final icon in _icons)
        TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontSize: 22,
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              color: const Color(0x0FFFFFFF),
            ),
          ),
        )..layout(),
    ];

    const step = 74.0;
    var row = 0;
    for (var y = 18.0; y < size.height; y += step, row++) {
      var col = 0;
      final shift = row.isOdd ? step / 2 : 0.0;
      for (var x = 14.0 + shift; x < size.width; x += step, col++) {
        final i = row * 3 + col;
        canvas.save();
        canvas.translate(x + 11, y + 11);
        canvas.rotate(((i % 5) - 2) * 0.14);
        painters[i % painters.length].paint(canvas, const Offset(-11, -11));
        canvas.restore();
      }
    }

    for (final p in painters) {
      p.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
