import 'dart:math' as math;

import 'package:flutter/material.dart';

/// بانر «قرية ثلجية» المتحرك: قرية دافئة الأنوار في سفح جبل، وتساقط ثلوج مستمر.
///
/// مبني بـ AnimationController وCustomPainter فقط، والحركة تعود لنقطة البداية
/// بسلاسة لأن كل الدورات أعداد صحيحة من مرات الحلقة.
/// - الرسم معزول في RepaintBoundary.
/// - يحترم «تقليل الحركة» في النظام فيظهر ثابتاً.
class SnowVillageBanner extends StatefulWidget {
  const SnowVillageBanner({super.key});

  @override
  State<SnowVillageBanner> createState() => _SnowVillageBannerState();
}

class _SnowVillageBannerState extends State<SnowVillageBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0.3;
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
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SnowVillagePainter(_controller),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SnowVillagePainter extends CustomPainter {
  final Animation<double> t;

  _SnowVillagePainter(this.t) : super(repaint: t);

  static const Color _snow = Color(0xFFF4F8FF);

  /// قمة ثلجية مثلثة فوق الجبل أو السقف أو الشجرة
  void _cap(Canvas canvas, double x, double y, double half, double depth) {
    canvas.drawPath(
      Path()
        ..moveTo(x, y)
        ..lineTo(x + half, y + depth)
        ..lineTo(x - half, y + depth)
        ..close(),
      Paint()..color = _snow.withValues(alpha: 0.92),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final v = t.value;
    final rect = Offset.zero & size;
    final s = (h / 120).clamp(0.5, 1.6).toDouble();

    // السماء: ليل شتوي بتدرج أزرق
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E1A33), Color(0xFF2A4470), Color(0xFF7A95BE)],
          stops: [0.0, 0.6, 1.0],
        ).createShader(rect),
    );

    // قمر ناعم بهالة
    final moon = Offset(w * 0.84, h * 0.2);
    canvas.drawCircle(
      moon,
      h * 0.14,
      Paint()
        ..color = const Color(0x33FFFFFF)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.06),
    );
    canvas.drawCircle(moon, h * 0.07, Paint()..color = const Color(0xFFF2F6FF));

    // الجبل البعيد مع قممه الثلجية
    canvas.drawPath(
      Path()
        ..moveTo(0, h)
        ..lineTo(0, h * 0.55)
        ..lineTo(w * 0.18, h * 0.30)
        ..lineTo(w * 0.32, h * 0.46)
        ..lineTo(w * 0.55, h * 0.18)
        ..lineTo(w * 0.75, h * 0.44)
        ..lineTo(w * 0.88, h * 0.34)
        ..lineTo(w, h * 0.50)
        ..lineTo(w, h)
        ..close(),
      Paint()..color = const Color(0xFF5B7299),
    );
    _cap(canvas, w * 0.55, h * 0.18, w * 0.07, h * 0.10);
    _cap(canvas, w * 0.18, h * 0.30, w * 0.05, h * 0.07);
    _cap(canvas, w * 0.88, h * 0.34, w * 0.04, h * 0.06);

    // الجبل القريب الأغمق
    canvas.drawPath(
      Path()
        ..moveTo(0, h)
        ..lineTo(0, h * 0.68)
        ..lineTo(w * 0.25, h * 0.42)
        ..lineTo(w * 0.45, h * 0.62)
        ..lineTo(w * 0.65, h * 0.38)
        ..lineTo(w * 0.90, h * 0.60)
        ..lineTo(w, h * 0.52)
        ..lineTo(w, h)
        ..close(),
      Paint()..color = const Color(0xFF2E4262),
    );
    _cap(canvas, w * 0.65, h * 0.38, w * 0.06, h * 0.09);
    _cap(canvas, w * 0.25, h * 0.42, w * 0.05, h * 0.07);

    // أرض ثلجية تنحدر بلطف
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.78)
        ..quadraticBezierTo(w * 0.5, h * 0.66, w, h * 0.80)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEAF2FF), Color(0xFFBCD0EA)],
        ).createShader(rect),
    );

    // البيوت: جدار خشبي وسقف بثلج وشباك دافئ يومض ببطء
    final by = h * 0.86;
    const houses = [
      (0.18, 0.08, 0.13),
      (0.30, 0.06, 0.09),
      (0.44, 0.09, 0.14),
      (0.59, 0.065, 0.10),
      (0.72, 0.08, 0.12),
    ];
    for (var i = 0; i < houses.length; i++) {
      final (xf, wf, hf) = houses[i];
      final x = w * xf;
      final bw = w * wf;
      final bh = h * hf;
      final top = by - bh;

      canvas.drawRect(
        Rect.fromLTWH(x, top, bw, bh),
        Paint()..color = const Color(0xFF4A3426),
      );
      canvas.drawPath(
        Path()
          ..moveTo(x - bw * 0.12, top)
          ..lineTo(x + bw * 0.5, top - bh * 0.7)
          ..lineTo(x + bw * 1.12, top)
          ..close(),
        Paint()..color = const Color(0xFF2B2030),
      );
      _cap(canvas, x + bw * 0.5, top - bh * 0.7, bw * 0.2, bh * 0.245);

      final glow = 0.75 + 0.25 * math.sin(2 * math.pi * (v * 2 + i * 0.37));
      final win = Rect.fromLTWH(x + bw * 0.40, by - bh * 0.62, bw * 0.20, bh * 0.30);
      canvas.drawCircle(
        win.center,
        bw * 0.22,
        Paint()
          ..color = const Color(0xFFFFC857).withValues(alpha: 0.35 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, bw * 0.12),
      );
      canvas.drawRect(
        win,
        Paint()..color = const Color(0xFFFFD27A).withValues(alpha: glow),
      );
    }

    // أشجار الصنوبر بقممها الثلجية
    const trees = [(0.04, 0.14), (0.12, 0.10), (0.93, 0.13), (0.97, 0.09)];
    for (final (xf, hf) in trees) {
      final x = w * xf;
      final th = h * hf;
      final tw = th * 0.55;
      canvas.drawPath(
        Path()
          ..moveTo(x, by - th)
          ..lineTo(x - tw / 2, by)
          ..lineTo(x + tw / 2, by)
          ..close(),
        Paint()..color = const Color(0xFF1E3D33),
      );
      _cap(canvas, x, by - th, tw * 0.25, th * 0.22);
    }

    // تساقط الثلوج: ندفات تنزل بسرعات مختلفة وتنجرف يميناً ويساراً
    final rnd = math.Random(21);
    final flake = Paint();
    for (var i = 0; i < 46; i++) {
      final x0 = rnd.nextDouble();
      final phase = rnd.nextDouble();
      final speed = rnd.nextBool() ? 1 : 2;
      final r = (0.8 + rnd.nextDouble() * 1.6) * s;
      final alpha = 0.55 + rnd.nextDouble() * 0.4;
      final fall = (phase + v * speed) % 1.0;
      final drift = math.sin(2 * math.pi * (v * speed) + phase * 6.28) * 0.02;
      flake.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset((x0 + drift) * w, -h * 0.05 + fall * h * 1.1),
        r,
        flake,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowVillagePainter oldDelegate) => false;
}
