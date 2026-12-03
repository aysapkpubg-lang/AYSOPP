import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار برونزي منقوش لصورة الحساب: حلقة نحاسية مع نقوش رمزية محفورة حولها.
/// يُغلّف أي صورة (child) ويقصّها دائرياً داخل الإطار.
class EngravedAvatarFrame extends StatelessWidget {
  final Widget child;
  final double size;

  const EngravedAvatarFrame({
    super.key,
    required this.child,
    this.size = 56,
  });

  @override
  Widget build(BuildContext context) {
    final inset = size * 0.16;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _EngravedFramePainter(),
          ),
          Padding(
            padding: EdgeInsets.all(inset),
            child: ClipOval(child: child),
          ),
        ],
      ),
    );
  }
}

class _EngravedFramePainter extends CustomPainter {
  // ألوان النحاس البرونزي للحلقة
  static const List<Color> _bronze = [
    Color(0xFFE2A873),
    Color(0xFF9C6234),
    Color(0xFF6B4020),
    Color(0xFFC8905A),
    Color(0xFFE2A873),
  ];

  // الرموز المنقوشة على الحلقة، تتكرر بالترتيب
  static const List<String> _motifs = ['٪', '+', '«', '~', ')'];

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.08;
    final ringR = size.width / 2 - stroke;

    // الحلقة النحاسية بتدرج دائري
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..shader = SweepGradient(colors: _bronze).createShader(
        Rect.fromCircle(center: c, radius: ringR + stroke),
      );
    canvas.drawCircle(c, ringR, ring);

    // حافة داخلية داكنة لإحساس النقش المحفور
    canvas.drawCircle(
      c,
      ringR - stroke / 2 - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF4A2A14),
    );

    // النقوش: كل رمز يُرسم مماساً للحلقة ومتجهاً نحو مركزها
    final fontSize = size.width * 0.085;
    const count = 20;
    for (int i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count;
      final p = c + Offset(math.cos(a), math.sin(a)) * ringR;
      final tp = TextPainter(
        text: TextSpan(
          text: _motifs[i % _motifs.length],
          style: TextStyle(
            color: const Color(0xFF3B2210),
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _EngravedFramePainter oldDelegate) => false;
}
