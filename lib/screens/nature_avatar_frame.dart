import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار «الطبيعة»: حلقة خضراء متدرجة بنعومة تحيط بستة أوراق صغيرة متناوبة الدرجات.
///
/// ثابت بلا حركة (لا AnimationController) لتبقى الشاشة خفيفة على الأجهزة الضعيفة.
/// الرسم معزول في RepaintBoundary فلا تُعاد رسم الصورة نفسها.
class NatureAvatarFrame extends StatelessWidget {
  final Widget child;
  final double size;

  const NatureAvatarFrame({
    super.key,
    required this.child,
    this.size = 56,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(size),
              painter: const _NatureFramePainter(),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.16),
            child: ClipOval(child: child),
          ),
        ],
      ),
    );
  }
}

class _NatureFramePainter extends CustomPainter {
  const _NatureFramePainter();

  static const List<Color> _ringColors = [
    Color(0xFFA8E6A1),
    Color(0xFF2ECC71),
    Color(0xFF1B7F4B),
    Color(0xFFA8E6A1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final ringR = s * 0.41;
    final ringW = s * 0.07;

    final rect = Rect.fromCircle(center: c, radius: ringR + ringW);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringW
      ..shader = const SweepGradient(colors: _ringColors).createShader(rect);
    canvas.drawCircle(c, ringR, ring);

    // ستة أوراق على الحلقة، بالتناوب بين درجتين من الأخضر
    final lightLeaf = Paint()..color = const Color(0xFF2ECC71);
    final darkLeaf = Paint()..color = const Color(0xFF1B7F4B);
    for (int i = 0; i < 6; i++) {
      final a = i * math.pi / 3 - math.pi / 2;
      final p = c + Offset(math.cos(a), math.sin(a)) * (ringR + ringW * 0.4);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + math.pi / 2);
      final leaf = Path()
        ..moveTo(0, -s * 0.06)
        ..quadraticBezierTo(s * 0.05, 0, 0, s * 0.06)
        ..quadraticBezierTo(-s * 0.05, 0, 0, -s * 0.06)
        ..close();
      canvas.drawPath(leaf, i.isEven ? lightLeaf : darkLeaf);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
