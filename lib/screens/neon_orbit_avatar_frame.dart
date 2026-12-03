import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار «النيون المداري» المتحرك: حلقة متدرجة تدور بألوان سماوي/بنفسجي/وردي،
/// توهّج ينبض بنعومة، ونيزكان صغيران يدوران حول الصورة في اتجاهين متعاكسين.
///
/// مبني بـ AnimationController + CustomPainter فقط (بدون مكتبات خارجية):
/// - الرسم معزول في RepaintBoundary فلا تُعاد رسم الصورة نفسها مع كل إطار.
/// - يتوقف تلقائياً مع الشاشات المخفية (TickerMode).
/// - يحترم إعداد «تقليل الحركة» في النظام فيظهر ثابتاً.
class NeonOrbitAvatarFrame extends StatefulWidget {
  final Widget child;
  final double size;

  const NeonOrbitAvatarFrame({
    super.key,
    required this.child,
    this.size = 56,
  });

  @override
  State<NeonOrbitAvatarFrame> createState() => _NeonOrbitAvatarFrameState();
}

class _NeonOrbitAvatarFrameState extends State<NeonOrbitAvatarFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0.15;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(size),
              painter: _NeonOrbitPainter(_controller),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.16),
            child: ClipOval(child: widget.child),
          ),
        ],
      ),
    );
  }
}

class _NeonOrbitPainter extends CustomPainter {
  final Animation<double> t;

  _NeonOrbitPainter(this.t) : super(repaint: t);

  static const List<Color> _colors = [
    Color(0xFF00E5FF),
    Color(0xFF7C4DFF),
    Color(0xFFFF4081),
    Color(0xFF7C4DFF),
    Color(0xFF00E5FF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final v = t.value;
    final spin = v * 2 * math.pi;

    final ringR = s * 0.41;
    final ringW = s * 0.07;
    final rect = Rect.fromCircle(center: c, radius: ringR + ringW);
    final shader = SweepGradient(
      colors: _colors,
      transform: GradientRotation(spin),
    ).createShader(rect);

    // توهّج ينبض بنعومة خلف الحلقة
    final pulse = 0.5 + 0.5 * math.sin(spin * 2);
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW * 1.3
        ..shader = shader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.035)
        ..color = Colors.white.withAlpha((90 + 90 * pulse).round()),
    );

    // الحلقة الأساسية الدوّارة
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW
        ..shader = shader,
    );

    // خط لامع رفيع على الحافة الداخلية
    canvas.drawCircle(
      c,
      ringR - ringW / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.01)
        ..color = Colors.white.withAlpha(150),
    );

    // نيزكان بذيل متلاشٍ، باتجاهين متعاكسين
    _comet(canvas, c, ringR, spin * 2, 1, s, Colors.white, 7);
    _comet(canvas, c, ringR - ringW * 0.15, -spin * 3 + math.pi, -1, s,
        const Color(0xFF80F0FF), 5);
  }

  void _comet(Canvas canvas, Offset c, double r, double angle, int dir,
      double s, Color color, int tail) {
    final paint = Paint();
    for (int i = 0; i < tail; i++) {
      final f = 1 - i / tail;
      final a = angle - dir * i * 0.1;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      paint.color = color.withAlpha((255 * f).round());
      canvas.drawCircle(p, s * 0.03 * (0.4 + 0.6 * f), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NeonOrbitPainter oldDelegate) =>
      oldDelegate.t != t;
}
