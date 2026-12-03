import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// فقاعة متروسة متحركة: مرسومة بالكامل بالكود (بلا صور)، مثل بقية الفقاعات المزخرفة.
/// التروس تدور في الزاويتين كآلة متشابكة: الكبير مع عقارب الساعة والصغير عكسها.
class GearBubbleFrame extends StatefulWidget {
  final Widget child;

  const GearBubbleFrame({super.key, required this.child});

  @override
  State<GearBubbleFrame> createState() => _GearBubbleFrameState();
}

class _GearBubbleFrameState extends State<GearBubbleFrame>
    with SingleTickerProviderStateMixin {
  // دورة الترس الكبير بالثواني
  static const double _periodSec = 12;

  // قيمة زمنية تتزايد باستمرار بلا إعادة، ويقرأها الرسم مباشرة (بلا إعادة بناء الويدجت)
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_onTick);

  void _onTick(Duration elapsed) {
    _t.value = elapsed.inMicroseconds / 1e6 / _periodSec;
  }

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10, left: 10),
      constraints: const BoxConstraints(minHeight: 60, minWidth: 150),
      child: CustomPaint(
        painter: _GearFramePainter(_t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(30, 24, 30, 12),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFF111111)),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// رسم الإطار والتروس. قيمة الزمن [time] = عدد الدورات منذ البداية
class _GearFramePainter extends CustomPainter {
  final ValueNotifier<double> time;

  _GearFramePainter(this.time) : super(repaint: time);

  // مساحة فوق الجسم للتروس العلوية
  static const double _top = 12;
  static const int _bigTeeth = 12;
  static const int _smallTeeth = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTRB(0, _top, w, h);
    final outer = RRect.fromRectAndRadius(body, const Radius.circular(18));

    // وهج أزرق خفيف
    canvas.drawRRect(
      outer.inflate(1),
      Paint()
        ..color = const Color(0x332A8BFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // الهيكل المعدني الداكن
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A424C), Color(0xFF1B2027), Color(0xFF2B3138)],
        ).createShader(body),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF07090B),
    );

    // الخط الأزرق النيون
    final neon = outer.deflate(4);
    canvas.drawRRect(
      neon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = const Color(0xFF2A8BFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawRRect(
      neon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF6CC4FF),
    );

    // الداخل الأبيض المائل للأزرق
    final inner = outer.deflate(7);
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFEAF2FF), Color(0xFFCFE4FF)],
        ).createShader(body),
    );
    canvas.save();
    canvas.clipRRect(inner);
    canvas.drawOval(
      Rect.fromLTWH(body.left + 14, body.top + 4, w * 0.45, (h - _top) * 0.28),
      Paint()..color = const Color(0x66FFFFFF),
    );
    canvas.restore();
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF2A8BFF),
    );

    // شرائط زرقاء مائلة وبراغي فضية في الزوايا
    _stripes(canvas, Offset(w - 66, _top + 8));
    _stripes(canvas, Offset(w * 0.55, h - 14));
    for (final p in [Offset(w - 10, _top + 10), Offset(w - 10, h - 12)]) {
      canvas.drawCircle(p, 3, Paint()..color = const Color(0xFFD9DEE5));
    }

    // التروس: الكبير والصغير في كل زاوية (أحجام صغيرة)
    final angle = time.value * 2 * math.pi;
    final ratio = _bigTeeth / _smallTeeth;
    _gear(canvas, Offset(18, _top + 2), 14, _bigTeeth, angle);
    _gear(canvas, Offset(40, _top), 8, _smallTeeth, -angle * ratio);
    _gear(canvas, Offset(w - 26, h - 6), 14, _bigTeeth, angle);
    _gear(canvas, Offset(w - 4, h - 6), 8, _smallTeeth, -angle * ratio);
  }

  void _stripes(Canvas canvas, Offset o) {
    final p = Paint()
      ..color = const Color(0xFF2A8BFF)
      ..strokeWidth = 4;
    for (int i = 0; i < 3; i++) {
      final x = o.dx + i * 12;
      canvas.drawLine(Offset(x, o.dy + 9), Offset(x + 9, o.dy), p);
    }
  }

  Offset _polar(Offset c, double angle, double r) =>
      c + Offset(math.cos(angle), math.sin(angle)) * r;

  void _gear(Canvas canvas, Offset c, double r, int teeth, double angle) {
    final root = r * 0.8;
    final step = 2 * math.pi / teeth;
    final path = Path();
    for (int i = 0; i < teeth; i++) {
      final a = angle + i * step;
      final pts = [
        _polar(c, a - step * 0.5, root),
        _polar(c, a - step * 0.28, r),
        _polar(c, a + step * 0.28, r),
        _polar(c, a + step * 0.5, root),
      ];
      if (i == 0) {
        path.moveTo(pts[0].dx, pts[0].dy);
      }
      for (final p in pts) {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();

    // جسم الترس بتدرج معدني
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF2F4F7), Color(0xFF8A929C), Color(0xFF4A525C)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF0B0E12),
    );

    // المركز: قرص داكن بحلقة زرقاء متوهجة
    final hub = r * 0.42;
    canvas.drawCircle(c, hub, Paint()..color = const Color(0xFF1C222A));
    canvas.drawCircle(
      c,
      hub,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF2A8BFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawCircle(c, hub * 0.4, Paint()..color = const Color(0xFF6CC4FF));
  }

  @override
  bool shouldRepaint(covariant _GearFramePainter oldDelegate) => false;
}
