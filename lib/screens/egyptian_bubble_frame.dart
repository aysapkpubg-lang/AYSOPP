import 'package:flutter/material.dart';

/// الفقاعة المصرية: إطار ذهبي على حجر رملي، شريط علوي من اللازورد والفيروز،
/// قرص الشمس المجنّح فوق الفقاعة، مع أهرامات ومفتاح الحياة (عنخ) خفيفين في الخلفية.
/// مرسومة بالكود بالكامل (بلا صور) وثابتة، فلا تكلّف الأداء في قوائم الدردشة.
class EgyptianBubbleFrame extends StatelessWidget {
  final Widget child;

  const EgyptianBubbleFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10, left: 12),
      constraints: const BoxConstraints(minHeight: 60, minWidth: 150),
      child: CustomPaint(
        painter: const _EgyptianFramePainter(),
        child: Padding(
          // الجسم يبدأ بعد 14 (مساحة القرص المجنّح)، والفرق بين الحشوتين 16 ليبقى النص في المنتصف
          padding: const EdgeInsets.fromLTRB(26, 29, 26, 13),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFF3B2410)),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _EgyptianFramePainter extends CustomPainter {
  const _EgyptianFramePainter();

  static const double _top = 14;
  static const double _frame = 3.5;
  static const double _bandH = 6;

  static const Color _lapis = Color(0xFF1B3A8C);
  static const Color _turquoise = Color(0xFF22B3A6);
  static const Color _outline = Color(0xFF5A3D08);
  static const Color _sun = Color(0xFFC62828);
  static const List<Color> _gold = [
    Color(0xFFF7DF8B),
    Color(0xFFD4A62A),
    Color(0xFF8E6410),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTRB(0, _top, w, h);
    final outer = RRect.fromRectAndRadius(body, const Radius.circular(16));
    final inner = outer.deflate(_frame);

    // ظل ناعم
    canvas.drawRRect(
      outer.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // الإطار الذهبي
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _gold,
        ).createShader(body),
    );

    // الداخل: حجر رملي
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF6DC), Color(0xFFF3DFA8), Color(0xFFE2C27A)],
        ).createShader(body),
    );

    canvas.save();
    canvas.clipRRect(inner);

    // شريط علوي: قطع لازورد وفيروز بينها فواصل ذهبية
    final bandTop = _top + _frame;
    canvas.drawRect(
      Rect.fromLTWH(0, bandTop, w, _bandH),
      Paint()..color = _gold[1],
    );
    final seg = Paint();
    int i = 0;
    for (double x = 0; x < w; x += 9, i++) {
      seg.color = i.isEven ? _lapis : _turquoise;
      canvas.drawRect(Rect.fromLTWH(x + 0.5, bandTop + 1, 8, _bandH - 2), seg);
    }

    // شريط سفلي رفيع
    final bottomTop = h - _frame - 4;
    canvas.drawRect(Rect.fromLTWH(0, bottomTop, w, 4), Paint()..color = _lapis);
    canvas.drawRect(
      Rect.fromLTWH(0, bottomTop - 1, w, 1),
      Paint()..color = _gold[1],
    );

    // أهرامات خفيفة في الزاوية السفلية اليمنى
    final ground = bottomTop - 1;
    final pyramid = Paint()..color = const Color(0x33A8791F);
    canvas.drawPath(
      Path()
        ..moveTo(w - 58, ground)
        ..lineTo(w - 36, ground - 21)
        ..lineTo(w - 14, ground)
        ..close(),
      pyramid,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - 36, ground)
        ..lineTo(w - 20, ground - 13)
        ..lineTo(w + 2, ground)
        ..close(),
      pyramid,
    );

    // مفتاح الحياة (عنخ) خفيف على اليسار
    final ankh = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x55A8791F);
    final cy = _top + (h - _top) * 0.58;
    canvas.drawOval(Rect.fromCenter(center: Offset(17, cy - 9), width: 8, height: 11), ankh);
    canvas.drawLine(Offset(17, cy - 3), Offset(17, cy + 11), ankh);
    canvas.drawLine(Offset(11.5, cy + 1), Offset(22.5, cy + 1), ankh);

    canvas.restore();

    // حدود الإطار
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _gold[2],
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _outline,
    );

    // قرص الشمس المجنّح فوق منتصف الفقاعة
    final cx = w / 2;
    final cyDisc = _top - 1;
    _wing(canvas, cx, cyDisc, -1);
    _wing(canvas, cx, cyDisc, 1);
    final disc = Offset(cx, cyDisc);
    canvas.drawCircle(disc, 5.5, Paint()..color = _sun);
    canvas.drawCircle(
      disc,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _gold[1],
    );
  }

  /// جناح واحد؛ dir = -1 لليسار و 1 لليمين.
  void _wing(Canvas canvas, double cx, double cy, int dir) {
    double x(double d) => cx + dir * d;
    double y(double d) => cy + d;

    final wing = Path()
      ..moveTo(x(5), y(0))
      ..cubicTo(x(12), y(-6), x(24), y(-4), x(34), y(4))
      ..cubicTo(x(24), y(6), x(12), y(7), x(5), y(3))
      ..close();

    canvas.drawPath(
      wing,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7DF8B), Color(0xFFC99A22)],
        ).createShader(Rect.fromLTWH(cx - 40, cy - 7, 80, 14)),
    );

    final feather = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..color = _lapis;
    for (int i = 0; i < 3; i++) {
      final d = 12.0 + i * 6.5;
      canvas.drawLine(Offset(x(d), y(-1.2 + i * 0.8)), Offset(x(d + 4), y(3.6 + i * 0.5)), feather);
    }

    canvas.drawPath(
      wing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = _outline,
    );
  }

  @override
  bool shouldRepaint(covariant _EgyptianFramePainter oldDelegate) => false;
}
