import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// فقاعة الصحراء: إطار رملي بصبار صغير وصخرة صغيرة، وحبيبات رمل صغيرة جداً تتساقط منه.
/// مرسومة بالكود بالكامل (بلا صور)، مثل بقية الفقاعات المزخرفة.
class DesertBubbleFrame extends StatefulWidget {
  final Widget child;

  const DesertBubbleFrame({super.key, required this.child});

  @override
  State<DesertBubbleFrame> createState() => _DesertBubbleFrameState();
}

class _DesertBubbleFrameState extends State<DesertBubbleFrame>
    with SingleTickerProviderStateMixin {
  // دورة سقوط الرمل بالثواني
  static const double _periodSec = 8;

  // قيمة زمنية تتزايد باستمرار بلا إعادة، ويقرأها الرسم مباشرة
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
        painter: _DesertFramePainter(_t),
        child: Padding(
          // الفرق بين الحشوة العلوية والسفلية يساوي مساحة الأعلى (16) ليبقى النص في المنتصف
          padding: const EdgeInsets.fromLTRB(26, 24, 26, 8),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFF4A2A0C)),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// حبة رمل واحدة: موضعها الأفقي ونقطة بدايتها وسرعتها وحجمها
class _Grain {
  final double x; // نسبة من العرض 0..1
  final double phase; // نقطة البداية في الدورة 0..1
  final double speed; // عدد مرات السقوط في الدورة (بطيء)
  final double radius;

  const _Grain(this.x, this.phase, this.speed, this.radius);
}

class _DesertFramePainter extends CustomPainter {
  final ValueNotifier<double> time;

  _DesertFramePainter(this.time) : super(repaint: time);

  // مساحة فوق الجسم للصبار والصخرة
  static const double _top = 16;

  // حبيبات ثابتة الترتيب (بذرة ثابتة حتى لا تتغير عند كل إطار)
  static final List<_Grain> _grains = () {
    final rnd = math.Random(7);
    return List.generate(
      60,
      (_) => _Grain(
        rnd.nextDouble(),
        rnd.nextDouble(),
        0.6 + rnd.nextDouble() * 0.8,
        0.5 + rnd.nextDouble() * 0.6,
      ),
    );
  }();

  static const Color _outline = Color(0xFF5A2E0C);
  static const Color _orange = Color(0xFFE8961E);
  static const Color _cream = Color(0xFFFFF3D6);
  static const Color _sand = Color(0xFFD9A441);
  static const Color _cactus = Color(0xFF7CC242);
  static const Color _cactusDark = Color(0xFF3F7A1C);
  static const Color _rock = Color(0xFFC9753A);
  static const Color _rockDark = Color(0xFF7A3D17);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTRB(0, _top, w, h);
    final outer = RRect.fromRectAndRadius(body, const Radius.circular(20));

    // الإطار البرتقالي السميك
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFC94D), _orange, Color(0xFFC96F12)],
        ).createShader(body),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = _outline,
    );

    // الداخل الرملي الكريمي
    final inner = outer.deflate(6);
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF8E6), _cream, Color(0xFFF9DDA0)],
        ).createShader(body),
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFE0A24E),
    );

    // تموجات كثبان في أسفل الداخل
    canvas.save();
    canvas.clipRRect(inner);
    final dune = Path()
      ..moveTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.25, h * 0.55, w * 0.5, h * 0.7)
      ..quadraticBezierTo(w * 0.75, h * 0.85, w, h * 0.66)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(dune, Paint()..color = const Color(0x33E0A24E));

    // حبيبات الرمل المتساقطة
    for (final g in _grains) {
      final progress = (g.phase + t * g.speed) % 1.0;
      final y = _top + progress * (h - _top);
      // تختفي تدريجياً قرب الحافة السفلية
      final alpha = (1 - progress).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(g.x * w, y),
        g.radius,
        Paint()..color = _sand.withValues(alpha: 0.35 + 0.5 * alpha),
      );
    }
    canvas.restore();

    // بعض ثقوب الحافة العلوية (مسامير صغيرة)
    for (final x in [w * 0.3, w * 0.7]) {
      canvas.drawCircle(Offset(x, _top + 8), 2, Paint()..color = _outline);
    }

    // صبار صغير على اليسار
    _cactusPlant(canvas, Offset(-4, h * 0.62), 0.6);

    // الصخرة الصغيرة في الزاوية اليمنى السفلية
    _rockGroup(canvas, Offset(w - 26, h - 22), 0.55);
  }

  void _cactusPlant(Canvas canvas, Offset base, double s) {
    final stem = Paint()..color = _cactus;
    final dark = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = _outline;
    final ribs = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _cactusDark;

    // الساق الرئيسية كبسولة عمودية
    final main = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx, base.dy - 56 * s, 18 * s, 56 * s),
      Radius.circular(9 * s),
    );
    canvas.drawRRect(main, stem);
    canvas.drawRRect(main, dark);
    for (double x = base.dx + 5 * s; x < base.dx + 18 * s; x += 5 * s) {
      canvas.drawLine(
        Offset(x, base.dy - 50 * s),
        Offset(x, base.dy - 6 * s),
        ribs,
      );
    }
    // ذراع جانبية
    final arm = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx + 14 * s, base.dy - 34 * s, 12 * s, 26 * s),
      Radius.circular(6 * s),
    );
    canvas.drawRRect(arm, stem);
    canvas.drawRRect(arm, dark);
  }

  void _rockGroup(Canvas canvas, Offset origin, double s) {
    final fill = Paint()..color = _rock;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = _outline;

    final big = Rect.fromLTWH(origin.dx, origin.dy + 10 * s, 44 * s, 30 * s);
    final small = Rect.fromLTWH(origin.dx + 28 * s, origin.dy, 30 * s, 24 * s);
    for (final r in [big, small]) {
      canvas.drawOval(r, fill);
      canvas.drawOval(r, edge);
      canvas.drawArc(
        r.deflate(4 * s),
        math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * s
          ..color = _rockDark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DesertFramePainter oldDelegate) => false;
}
