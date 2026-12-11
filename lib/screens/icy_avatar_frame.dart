import 'dart:math' as math;

import 'package:flutter/material.dart';

/// إطار «الصقيع» المتحرك: حلقة جليدية زرقاء فاتحة تدور ببطء، ولمعان أبيض ينزلق
/// فوقها، وشظايا بلورية صغيرة تدور حول الصورة وتومض، وندفات تنجرف للخارج
/// ثم تتلاشى. كل ذلك من AnimationController وCustomPainter فقط.
///
/// - الرسم معزول في RepaintBoundary فلا تُعاد رسم الصورة مع كل إطار.
/// - يتوقف تلقائياً مع الشاشات المخفية (التحكم بالـ vsync).
/// - يحترم «تقليل الحركة» في النظام فيظهر ثابتاً.
class IcyAvatarFrame extends StatefulWidget {
  final Widget child;
  final double size;

  const IcyAvatarFrame({
    super.key,
    required this.child,
    this.size = 56,
  });

  @override
  State<IcyAvatarFrame> createState() => _IcyAvatarFrameState();
}

class _IcyAvatarFrameState extends State<IcyAvatarFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0.2;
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
              painter: _IcyFramePainter(_controller),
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

class _IcyFramePainter extends CustomPainter {
  final Animation<double> t;

  _IcyFramePainter(this.t) : super(repaint: t);

  static const List<Color> _ringColors = [
    Color(0xFFE6F8FF),
    Color(0xFF7FD8FF),
    Color(0xFF3AA0FF),
    Color(0xFFBDEBFF),
    Color(0xFFE6F8FF),
  ];

  static const Color _frost = Color(0xFF9EE3FF);
  static const Color _shardWhite = Color(0xFFFFFFFF);
  static const Color _shardIce = Color(0xFFB3E5FF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final v = t.value;
    final spin = v * 2 * math.pi;

    final ringR = s * 0.41;
    final ringW = s * 0.07;
    final rect = Rect.fromCircle(center: c, radius: ringR + ringW);

    // هالة صقيعية تنبض بهدوء خلف الحلقة
    final pulse = 0.5 + 0.5 * math.sin(spin * 2);
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW * 1.4
        ..color = _frost.withAlpha((70 + 80 * pulse).round())
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.04),
    );

    // الحلقة الجليدية الدوّارة
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW
        ..shader = SweepGradient(
          colors: _ringColors,
          transform: GradientRotation(spin),
        ).createShader(rect),
    );

    // لمعان أبيض ينزلق على الحلقة بخلاف اتجاه الدوران
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: ringR),
      -spin * 1.5,
      0.75,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW * 0.55
        ..strokeCap = StrokeCap.round
        ..color = _shardWhite.withAlpha(230)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.012),
    );

    // خط رفيع لامع على الحافة الداخلية
    canvas.drawCircle(
      c,
      ringR - ringW / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.01)
        ..color = _shardWhite.withAlpha(160),
    );

    // ست شظايا بلورية تدور ببطء وتومض بتأخّر بين كل واحدة والأخرى
    for (int i = 0; i < 6; i++) {
      final a = i * math.pi / 3 + spin * 0.5;
      final r = ringR + ringW * 0.9;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      final twinkle = 0.5 + 0.5 * math.sin(spin * 3 + i);
      final h = s * 0.045;
      final w = s * 0.02;
      final shard = Path()
        ..moveTo(0, -h)
        ..lineTo(w, 0)
        ..lineTo(0, h)
        ..lineTo(-w, 0)
        ..close();
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + math.pi / 4);
      canvas.drawPath(
        shard,
        Paint()
          ..color = (i.isEven ? _shardWhite : _shardIce)
              .withAlpha((170 + 85 * twinkle).round()),
      );
      canvas.restore();
    }

    // ندفات صغيرة تنجرف للخارج ثم تتلاشى، بأطوار متفاوتة
    for (int i = 0; i < 4; i++) {
      final phase = (v * 2 + i / 4) % 1;
      final angle = i * math.pi / 2 + math.pi / 4;
      final dist = ringR + ringW * (1.1 + phase * 1.1);
      final p = c + Offset(math.cos(angle), math.sin(angle)) * dist;
      final fade = 1 - phase;
      canvas.drawCircle(
        p,
        s * 0.018 * (0.5 + 0.5 * fade),
        Paint()..color = _shardWhite.withAlpha((230 * fade).round()),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IcyFramePainter oldDelegate) =>
      oldDelegate.t != t;
}
