import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'bubble_styles.dart';
import 'icy_bubble_frame.dart';
import 'premium_send_effect.dart';

/// فقاعة الرسائل: حسب المظهر المختار للمرسل، وإن لم يختر فالعادية أو الموثق.
/// verified و styleId و senderTier تُحسبان من الشاشة، فلا تُفتح اتصالات لكل رسالة.
class ChatBubbleFrame extends StatelessWidget {
  final bool verified;
  final bool isMe;
  // معرّف المظهر المختار لمرسل الرسالة (null = لم يختر)
  final String? styleId;
  // لم يعد مستخدماً (نظام الباقات أُلغي). أُبقي ليبقى الاستدعاء القديم صالحاً
  final int senderTier;
  // الرسالة وصلت للتو (لا يُشغَّل التأثير على الرسائل القديمة)
  final bool fresh;
  final Widget child;

  const ChatBubbleFrame({
    super.key,
    required this.verified,
    required this.isMe,
    required this.child,
    this.styleId,
    this.senderTier = 0,
    this.fresh = false,
  });

  @override
  Widget build(BuildContext context) {
    // الفقاعة الثلجية لها تأثيرها الخاص، والفقاعة المصرية تأخذ التأثير الذهبي.
    // لا يستطيع اختيار هاتين الفقاعتين إلا من منحه المشرف إياهما،
    // فظهور التأثير مرتبط بالمظهر المختار فقط.
    if (styleId == 'icy') {
      return IcySendEffect(
        active: true,
        fresh: fresh,
        child: _frame(context),
      );
    }
    return PremiumSendEffect(
      active: styleId == 'egyptian',
      fresh: fresh,
      child: _frame(context),
    );
  }

  Widget _frame(BuildContext context) {
    // المظهر المزخرف المختار له الأولوية
    final chosen = bubbleForStyle(styleId, child);
    if (chosen != null) return chosen;
    // فقاعة الموثق: تظهر فقط إذا اختارها الموثق بنفسه
    if (verified && styleId == 'royal') {
      return VerifiedBubble(child: child);
    }
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        // تدرج فاتح بنص داكن ليبقى واضحاً فوق الخلفية الداكنة
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isMe
              ? const [Color(0xFFDCEBFF), Color(0xFFC9DBFF)]
              : const [Color(0xFFFFFFFF), Color(0xFFEDF2F9)],
        ),
        // زاوية صغيرة من جهة المرسل: رسائلي على اليسار
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(isMe ? 5 : 20),
          bottomRight: Radius.circular(isMe ? 20 : 5),
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Color(0xFF111111)),
        child: child,
      ),
    );
  }
}

/// شفافية الانعكاس: تظهر تدريجياً ثم تختفي، وصفر في باقي الدورة (5 ثوانٍ)
double _sheenOpacity(double t) {
  if (t < 0.15) return t / 0.15;
  if (t < 0.45) return 1;
  if (t < 0.6) return 1 - (t - 0.45) / 0.15;
  return 0;
}

/// فقاعة الحساب الموثق.
/// الجسم والشارة مرسومان مرة واحدة ومعزولان عن الحركة،
/// والحركة الوحيدة هي الانعكاس داخل طبقته الصغيرة.
class VerifiedBubble extends StatefulWidget {
  final Widget child;

  const VerifiedBubble({super.key, required this.child});

  @override
  State<VerifiedBubble> createState() => _VerifiedBubbleState();
}

class _VerifiedBubbleState extends State<VerifiedBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10, left: 10),
      constraints: const BoxConstraints(minHeight: 52),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // جسم الفقاعة + المحتوى + الانعكاس (الانعكاس يُقص داخل الرسم نفسه، بلا طبقات إضافية)
          RepaintBoundary(
            child: CustomPaint(
              painter: _BubblePainter(),
              child: Stack(
                children: [
                  // حد أدنى للعرض حتى تبقى الزخارف سليمة مع الرسائل القصيرة
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 110),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 26, vertical: 9),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white),
                        child: widget.child,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _c,
                          builder: (context, _) => CustomPaint(
                            painter: _SheenPainter(_c.value),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // شارة التوثيق: ثابتة الحجم ومعزولة عن الإعادة
          PositionedDirectional(
            start: -8,
            top: -10,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: const Size(30, 30),
                  painter: _BadgePainter(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// الانعكاس الزجاجي المائل: يُقص بشكل الكبسولة داخل الرسم، ويتحرك ببطء
class _SheenPainter extends CustomPainter {
  final double t;

  _SheenPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final o = _sheenOpacity(t);
    if (o <= 0) return;

    final sweep = (t / 0.6).clamp(0.0, 1.0);
    final cx = -0.3 * size.width + 1.6 * size.width * sweep;
    final band = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 0.22,
      height: size.height * 2.4,
    );

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
    );
    canvas.translate(cx, size.height / 2);
    canvas.rotate(-0.5);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0x00FFFFFF),
            Color.fromARGB((0x26 * o).round(), 255, 255, 255),
            const Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(band),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SheenPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// رسم جسم الفقاعة: كبسولة كحلية بتدرج، ونقش خفيف، وأطراف لامعة، وإطار ذهبي، وزخارف
class _BubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // توهج أزرق خفيف بلون ثابت
    canvas.drawRRect(
      outer.inflate(2),
      Paint()..color = const Color(0x332A6BFF),
    );

    // التعبئة: تدرج كحلي عميق
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1F63), Color(0xFF071446), Color(0xFF12389A)],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(outer);
    _lattice(canvas, size);
    _swoosh(canvas, size, left: true);
    _swoosh(canvas, size, left: false);
    canvas.restore();

    // الإطار الذهبي
    canvas.drawRRect(
      outer.deflate(1.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..shader = const LinearGradient(
          colors: [
            Color(0xFFFFF1B8),
            Color(0xFFD9A441),
            Color(0xFFFFE08A),
            Color(0xFFB7791F),
          ],
        ).createShader(rect),
    );

    // خط ذهبي داخلي رفيع
    canvas.drawRRect(
      outer.deflate(6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x66FFE08A),
    );

    // ماسات زخرفية في منتصف الحافتين
    final cx = size.width / 2;
    _diamond(canvas, Offset(cx, 0), 7);
    _diamond(canvas, Offset(cx, size.height), 7);
    _diamond(canvas, Offset(cx - 22, 0), 3.5);
    _diamond(canvas, Offset(cx + 22, 0), 3.5);
    _diamond(canvas, Offset(cx - 22, size.height), 3.5);
    _diamond(canvas, Offset(cx + 22, size.height), 3.5);
  }

  // نقش ماسي خفيف في الطرفين، برسم واحد للمسار كله
  void _lattice(Canvas canvas, Size size) {
    const step = 16.0;
    const r = 6.0;
    final path = Path();
    for (double x = 0; x <= size.width; x += step) {
      final inEnds = x < size.width * 0.28 || x > size.width * 0.72;
      if (!inEnds) continue;
      for (double y = 0; y <= size.height; y += step) {
        path
          ..moveTo(x, y - r)
          ..lineTo(x + r, y)
          ..lineTo(x, y + r)
          ..lineTo(x - r, y)
          ..close();
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x1A8EC5FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  void _swoosh(Canvas canvas, Size s, {required bool left}) {
    final w = s.width;
    final h = s.height;
    final path = Path();
    if (left) {
      path
        ..moveTo(0, h * 0.75)
        ..quadraticBezierTo(w * 0.12, h * 0.05, w * 0.30, h * 0.02)
        ..quadraticBezierTo(w * 0.10, h * 0.30, 0, h * 0.75)
        ..close();
    } else {
      path
        ..moveTo(w, h * 0.25)
        ..quadraticBezierTo(w * 0.88, h * 0.95, w * 0.70, h * 0.98)
        ..quadraticBezierTo(w * 0.90, h * 0.70, w, h * 0.25)
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x995AB8FF), Color(0x551E6BFF)],
        ).createShader(Offset.zero & s),
    );
  }

  void _diamond(Canvas canvas, Offset o, double r) {
    final outerPath = Path()
      ..moveTo(o.dx, o.dy - r)
      ..lineTo(o.dx + r, o.dy)
      ..lineTo(o.dx, o.dy + r)
      ..lineTo(o.dx - r, o.dy)
      ..close();
    canvas.drawPath(outerPath, Paint()..color = const Color(0xFFD9A441));
    final inner = Path()
      ..moveTo(o.dx, o.dy - r * 0.5)
      ..lineTo(o.dx + r * 0.5, o.dy)
      ..lineTo(o.dx, o.dy + r * 0.5)
      ..lineTo(o.dx - r * 0.5, o.dy)
      ..close();
    canvas.drawPath(inner, Paint()..color = const Color(0xFF3D9BFF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// شارة التوثيق: ختم مموج أزرق بإطار ذهبي وعلامة صح بيضاء
class _BadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 3;

    final seal = Path();
    const n = 96;
    for (int i = 0; i <= n; i++) {
      final th = 2 * math.pi * i / n;
      final rr = r * (0.93 + 0.07 * math.cos(8 * th));
      final x = c.dx + rr * math.cos(th);
      final y = c.dy + rr * math.sin(th);
      if (i == 0) {
        seal.moveTo(x, y);
      } else {
        seal.lineTo(x, y);
      }
    }
    seal.close();

    canvas.drawPath(
      seal,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6CB8FF), Color(0xFF0A5BD6)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      seal,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = const Color(0xFFE8B84A),
    );

    final check = Path()
      ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.12, c.dy + r * 0.32)
      ..lineTo(c.dx + r * 0.42, c.dy - r * 0.28);
    canvas.drawPath(
      check,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.22
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
