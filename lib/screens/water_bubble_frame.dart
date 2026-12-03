import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// فقاعة الماء: إطار زجاجي أزرق بتموجات مائية تتحرك داخله، وقطرات تتناثر من الزوايا،
/// وفقاعات صغيرة تطفو للأعلى. مرسومة بالكود بالكامل (بلا صور).
class WaterBubbleFrame extends StatefulWidget {
  final Widget child;

  const WaterBubbleFrame({super.key, required this.child});

  @override
  State<WaterBubbleFrame> createState() => _WaterBubbleFrameState();
}

class _WaterBubbleFrameState extends State<WaterBubbleFrame>
    with SingleTickerProviderStateMixin {
  // دورة الحركة بالثواني (وحدة الزمن = دورة واحدة)
  static const double _periodSec = 6;

  // زمن يتزايد باستمرار بلا إعادة، فلا تنقطع الحركة ولا تقفز عند نهاية الدورة
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final Ticker _ticker = createTicker((elapsed) {
    _t.value = elapsed.inMicroseconds / 1e6 / _periodSec;
  });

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
      margin: const EdgeInsets.only(top: 12, left: 12),
      constraints: const BoxConstraints(minHeight: 60, minWidth: 150),
      child: CustomPaint(
        painter: _WaterFramePainter(_t),
        child: Padding(
          // الفرق بين الحشوة العلوية والسفلية يساوي مساحة الأعلى (14) ليبقى النص في المنتصف
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 14),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFF063A7A)),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// فقاعة ماء صاعدة: موضعها الأفقي وطورها وحجمها
class _Bubble {
  final double x; // نسبة من العرض 0..1
  final double phase; // نقطة البداية في الدورة 0..1
  final double radius;

  const _Bubble(this.x, this.phase, this.radius);
}

class _WaterFramePainter extends CustomPainter {
  final ValueNotifier<double> time;

  _WaterFramePainter(this.time) : super(repaint: time);

  // مساحة فوق الجسم للقطرات المتناثرة
  static const double _top = 14;

  static const Color _deep = Color(0xFF0A4FB8);
  static const Color _blue = Color(0xFF1AA7F5);

  static final List<_Bubble> _bubbles = () {
    final rnd = math.Random(11);
    return List.generate(
      9,
      (_) => _Bubble(
        0.05 + rnd.nextDouble() * 0.9,
        rnd.nextDouble(),
        2 + rnd.nextDouble() * 2.5,
      ),
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTRB(0, _top, w, h);
    final outer = RRect.fromRectAndRadius(body, const Radius.circular(26));

    // الجسم الأزرق الخارجي
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2CC8FF), Color(0xFF0A7FE0), Color(0xFF0656B5)],
        ).createShader(body),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = _deep,
    );

    // الداخل الزجاجي الفاتح
    final inner = outer.deflate(6);
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF4FCFF), Color(0xFFD2F1FF), Color(0xFFA9E4FF)],
        ).createShader(body),
    );

    canvas.save();
    canvas.clipRRect(inner);

    // لمعة زجاجية في الأعلى
    canvas.drawOval(
      Rect.fromLTWH(14, _top + 8, w * 0.5, (h - _top) * 0.14),
      Paint()..color = const Color(0x66FFFFFF),
    );

    // ثلاث طبقات من التموجات تتحرك بسرعات واتجاهات مختلفة
    _wave(canvas, w, h,
        base: h * 0.66, amp: 7, freq: 1.6, phase: t * 2 * math.pi,
        color: const Color(0x6638B6FF), crest: true);
    _wave(canvas, w, h,
        base: h * 0.74, amp: 6, freq: 2.2,
        phase: -t * 2 * math.pi * 1.3 + 1.0,
        color: const Color(0x7A16A0F5), crest: true);
    _wave(canvas, w, h,
        base: h * 0.85, amp: 4, freq: 1.2,
        phase: t * 2 * math.pi * 0.7 + 2.0,
        color: const Color(0xAA0E8EEB), crest: false);

    // فقاعات ماء صاعدة من القاع
    for (final b in _bubbles) {
      final progress = (b.phase + t) % 1.0;
      final y = h - progress * (h - _top);
      final x = b.x * w + math.sin(progress * 2 * math.pi) * 3;
      canvas.drawCircle(
        Offset(x, y),
        b.radius,
        Paint()..color = const Color(0x55FFFFFF),
      );
      canvas.drawCircle(
        Offset(x, y),
        b.radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = _blue,
      );
    }
    canvas.restore();

    // الحد الأزرق الداخلي
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _blue,
    );

    // قطرات متناثرة من الزاوية العلوية اليسرى والسفلية اليمنى
    _droplet(canvas, const Offset(14, 8), 6.5);
    _droplet(canvas, const Offset(40, _top - 6), 4.5);
    _droplet(canvas, Offset(w * 0.5, _top - 4), 3.5);
    _droplet(canvas, Offset(w - 12, h - 32), 5.5);
    _droplet(canvas, Offset(w - 4, h - 16), 3.5);
  }

  // موجة: منحنى جيبي يملأ الجسم حتى الأسفل، واختيارياً خط لامع أعلاها
  void _wave(
    Canvas canvas,
    double w,
    double h, {
    required double base,
    required double amp,
    required double freq,
    required double phase,
    required Color color,
    required bool crest,
  }) {
    final top = Path()..moveTo(0, base);
    for (double x = 0; x <= w; x += 4) {
      final y = base + amp * math.sin(x / w * 2 * math.pi * freq + phase);
      top.lineTo(x, y);
    }
    final fill = Path.from(top)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(fill, Paint()..color = color);

    if (crest) {
      canvas.drawPath(
        top,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xAAFFFFFF),
      );
    }
  }

  // قطرة: دائرة لامعة بحد أزرق
  void _droplet(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFFFFF), Color(0xFF3CC8FF), Color(0xFF0A7FE0)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _deep,
    );
  }

  @override
  bool shouldRepaint(covariant _WaterFramePainter oldDelegate) => false;
}
