import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار فرعوني لباقة بريميوم: حلقة ذهبية، طوق من اللازورد والفيروز،
/// وقرص الشمس المجنّح فوق الصورة. يُغلّف أي صورة (child) ويقصّها دائرياً.
class PharaonicAvatarFrame extends StatelessWidget {
  final Widget child;
  final double size;

  const PharaonicAvatarFrame({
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
            painter: const _PharaonicFramePainter(),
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

class _PharaonicFramePainter extends CustomPainter {
  const _PharaonicFramePainter();

  static const List<Color> _gold = [
    Color(0xFFF7DF8B),
    Color(0xFFD4A62A),
    Color(0xFF8E6410),
    Color(0xFFE8C45A),
    Color(0xFFF7DF8B),
  ];
  static const Color _lapis = Color(0xFF1B3A8C);
  static const Color _turquoise = Color(0xFF22B3A6);
  static const Color _outline = Color(0xFF5A3D08);
  static const Color _sun = Color(0xFFC62828);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final goldShader = SweepGradient(colors: _gold).createShader(
      Rect.fromCircle(center: c, radius: s / 2),
    );

    // الحلقة الذهبية الخارجية
    final outerStroke = s * 0.07;
    canvas.drawCircle(
      c,
      s / 2 - outerStroke / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outerStroke
        ..shader = goldShader,
    );

    // طوق من قطع اللازورد والفيروز المتناوبة
    final bandStroke = s * 0.05;
    final bandR = s / 2 - outerStroke - bandStroke / 2;
    const segments = 28;
    const gap = 0.05;
    final sweep = 2 * math.pi / segments;
    final segPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = bandStroke;
    for (int i = 0; i < segments; i++) {
      segPaint.color = i.isEven ? _lapis : _turquoise;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: bandR),
        i * sweep + gap / 2,
        sweep - gap,
        false,
        segPaint,
      );
    }

    // خط ذهبي داخلي ملاصق للصورة
    canvas.drawCircle(
      c,
      s * 0.365,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.02
        ..shader = goldShader,
    );

    // معينات ذهبية صغيرة على الجانبين وأسفل الإطار
    for (final a in const [0.0, math.pi / 2, math.pi]) {
      final p = c + Offset(math.cos(a), math.sin(a)) * (s / 2 - outerStroke / 2);
      _diamond(canvas, p, s * 0.045);
    }

    // قرص الشمس المجنّح في الأعلى
    final top = Offset(c.dx, s * 0.075);
    _wing(canvas, top, s, -1);
    _wing(canvas, top, s, 1);
    canvas.drawCircle(top, s * 0.07, Paint()..color = _sun);
    canvas.drawCircle(
      top,
      s * 0.07,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.016)
        ..shader = goldShader,
    );
  }

  void _diamond(Canvas canvas, Offset p, double r) {
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..lineTo(p.dx + r * 0.75, p.dy)
      ..lineTo(p.dx, p.dy + r)
      ..lineTo(p.dx - r * 0.75, p.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFF2D36B));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _outline,
    );
  }

  /// جناح واحد؛ dir = -1 لليسار و 1 لليمين.
  void _wing(Canvas canvas, Offset o, double s, int dir) {
    double x(double f) => o.dx + dir * f * s;
    double y(double f) => o.dy + f * s;

    final wing = Path()
      ..moveTo(x(0.06), y(0))
      ..cubicTo(x(0.13), y(-0.04), x(0.24), y(-0.025), x(0.31), y(0.045))
      ..cubicTo(x(0.23), y(0.055), x(0.12), y(0.06), x(0.06), y(0.025))
      ..close();

    canvas.drawPath(
      wing,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7DF8B), Color(0xFFC99A22)],
        ).createShader(Rect.fromLTWH(0, o.dy - s * 0.05, s, s * 0.12)),
    );

    // ريش الجناح
    final feather = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, s * 0.01)
      ..strokeCap = StrokeCap.round
      ..color = _lapis;
    for (int i = 0; i < 3; i++) {
      final t = 0.12 + i * 0.065;
      canvas.drawLine(
        Offset(x(t), y(-0.012 + i * 0.006)),
        Offset(x(t + 0.045), y(0.032 + i * 0.006)),
        feather,
      );
    }

    canvas.drawPath(
      wing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, s * 0.008)
        ..color = _outline,
    );
  }

  @override
  bool shouldRepaint(covariant _PharaonicFramePainter oldDelegate) => false;
}
