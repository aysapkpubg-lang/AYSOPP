import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار بلاتين لصورة الحساب: حلقة معدنية فضية فاتحة مع زخارف ماسية حولها.
/// يُغلّف أي صورة (child) ويقصّها دائرياً داخل الإطار.
class PlatinumAvatarFrame extends StatelessWidget {
  final Widget child;
  final double size;

  const PlatinumAvatarFrame({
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
            painter: _PlatinumFramePainter(),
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

class _PlatinumFramePainter extends CustomPainter {
  // ألوان البلاتين: فضي فاتح مع ظلال رمادية باردة
  static const List<Color> _metal = [
    Color(0xFFF7F9FC),
    Color(0xFFC3CBD6),
    Color(0xFF8D98A8),
    Color(0xFFE6EBF2),
    Color(0xFFF7F9FC),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.07;
    final ringR = size.width / 2 - stroke;

    // الحلقة المعدنية بتدرج دائري يعطي انعكاساً لامعاً
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..shader = SweepGradient(colors: _metal).createShader(
        Rect.fromCircle(center: c, radius: ringR + stroke),
      );
    canvas.drawCircle(c, ringR, ring);

    // خط داخلي رفيع فاتح لإحساس الحافة المصقولة
    canvas.drawCircle(
      c,
      ringR - stroke / 2 - 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.85),
    );

    // زخارف ماسية موزعة على الحلقة
    final diamondPaint = Paint()..color = const Color(0xFFFFFFFF);
    final diamondEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0xFF6E7A8C);
    final d = size.width * 0.055;
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final p = c + Offset(math.cos(a), math.sin(a)) * ringR;
      final path = Path()
        ..moveTo(p.dx, p.dy - d)
        ..lineTo(p.dx + d * 0.7, p.dy)
        ..lineTo(p.dx, p.dy + d)
        ..lineTo(p.dx - d * 0.7, p.dy)
        ..close();
      canvas.drawPath(path, diamondPaint);
      canvas.drawPath(path, diamondEdge);
    }

    // نقاط صغيرة بين الماسات لزيادة الزخرفة
    final dotPaint = Paint()..color = const Color(0xFFB4BECC);
    for (int i = 0; i < 12; i++) {
      final a = (i + 0.5) * math.pi / 6;
      final p = c + Offset(math.cos(a), math.sin(a)) * (ringR + stroke * 0.9);
      canvas.drawCircle(p, size.width * 0.013, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PlatinumFramePainter oldDelegate) => false;
}
