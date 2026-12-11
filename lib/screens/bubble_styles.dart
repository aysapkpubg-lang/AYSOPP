import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'desert_bubble_frame.dart';
import 'egyptian_bubble_frame.dart';
import 'gear_bubble_frame.dart';
import 'icy_bubble_frame.dart';
import 'water_bubble_frame.dart';

/// بناء فقاعات الدردشة المزخرفة (المظاهر العادية).
/// البنية مثل فقاعة الموثق (هامش، حد أدنى للعرض، مسافات داخلية) بدون انعكاس متحرك.
/// المظاهر الفاخرة (مثل فقاعة الموثق) تُبنى في verified_bubble.dart.

class _Look {
  final List<Color> body;
  final Color border;
  final Color glow;
  final Color shine;
  final Color text;
  final Color deco;
  // الزخارف المطلوبة لهذا المظهر
  final Set<String> decos;

  const _Look({
    required this.body,
    required this.border,
    required this.glow,
    required this.shine,
    required this.text,
    required this.deco,
    required this.decos,
  });
}

/// المظاهر المزخرفة حسب معرّفها المحفوظ في user_bubble_style
const Map<String, _Look> _looks = {
  // أزرق زجاجي مع خطوط مائلة خفيفة
  'glass_check': _Look(
    body: [Color(0xFF2E8BFF), Color(0xFF0A55DD), Color(0xFF062A8C)],
    border: Color(0xFF0B6BFF),
    glow: Color(0x553D8BFF),
    shine: Color(0x66FFFFFF),
    text: Color(0xFFFFFFFF),
    deco: Color(0xE6FFFFFF),
    decos: {'streaks'},
  ),
  // بنفسجي لامع مع شرارة ونجوم
  'glass_violet': _Look(
    body: [Color(0xFFF4F0FF), Color(0xFFDCD0FB), Color(0xFFBFA6F4)],
    border: Color(0xFF5B2BD8),
    glow: Color(0x446A3FE0),
    shine: Color(0xCCFFFFFF),
    text: Color(0xFF111111),
    deco: Color(0xFF5B2BD8),
    decos: {'burst', 'sparkle'},
  ),
  // قطّة صفراء بأذنين وذيل ومخالب
  'cat_yellow': _Look(
    body: [Color(0xFFFFF9D6), Color(0xFFFFEA85), Color(0xFFFFD640)],
    border: Color(0xFFE09A12),
    glow: Color(0x33FFC107),
    shine: Color(0xCCFFFFFF),
    text: Color(0xFF111111),
    deco: Color(0xFFF2A60C),
    decos: {'ears', 'whiskers', 'tail', 'paw'},
  ),
  // سماوي زجاجي مع نجوم وشرارة
  'glass_sky': _Look(
    body: [Color(0xFFFFFFFF), Color(0xFFE2F1FF), Color(0xFFBEE0FF)],
    border: Color(0xFF1E88FF),
    glow: Color(0x441E88FF),
    shine: Color(0xCCFFFFFF),
    text: Color(0xFF111111),
    deco: Color(0xFF1E88FF),
    decos: {'burst', 'sparkle'},
  ),
  // فقاعة ملكية: أسود وذهبي مع زخارف نجمية راقية
  'royal_gold': _Look(
    body: [Color(0xFF3A3A3A), Color(0xFF1A1A1A), Color(0xFF050505)],
    border: Color(0xFFD4AF37),
    glow: Color(0x55D4AF37),
    shine: Color(0x33FFD700),
    text: Color(0xFFFFD700),
    deco: Color(0xFFD4AF37),
    decos: {'sparkle', 'burst'},
  ),
  // فقاعة كروم: معدن فضي بانعكاسات لامعة
  'chrome': _Look(
    body: [Color(0xFFFFFFFF), Color(0xFFC9CED6), Color(0xFF8A929E)],
    border: Color(0xFF6B737F),
    glow: Color(0x44B0BAC8),
    shine: Color(0xEEFFFFFF),
    text: Color(0xFF111111),
    deco: Color(0x66FFFFFF),
    decos: {'streaks'},
  ),
  // رمادي مضلّع
  'ribbed_grey': _Look(
    body: [Color(0xFFF0F0F0), Color(0xFFBDBDBD), Color(0xFF8F8F8F)],
    border: Color(0xFFD0D0D0),
    glow: Color(0x33000000),
    shine: Color(0x88FFFFFF),
    text: Color(0xFF111111),
    deco: Color(0x33000000),
    decos: {'ribs'},
  ),
};

/// يعيد فقاعة المظهر المحدد لعرض [child]، أو null إن لم يكن المظهر من المظاهر المزخرفة
Widget? bubbleForStyle(String? id, Widget child) {
  // الفقاعة المتروسة المتحركة (تُمنح يدوياً من لوحة الأدمن)
  if (id == 'gear') {
    return GearBubbleFrame(child: child);
  }
  if (id == 'desert') {
    return DesertBubbleFrame(child: child);
  }
  if (id == 'egyptian') {
    return EgyptianBubbleFrame(child: child);
  }
  if (id == 'water') {
    return WaterBubbleFrame(child: child);
  }
  if (id == 'icy') {
    return IcyBubbleFrame(child: child);
  }
  final look = id == null ? null : _looks[id];
  if (look == null) return null;
  return _StyledBubble(look: look, child: child);
}

/// الفقاعة المزخرفة: هامش وحد أدنى للعرض ومسافات داخلية مثل فقاعة الموثق
class _StyledBubble extends StatelessWidget {
  final _Look look;
  final Widget child;

  const _StyledBubble({required this.look, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10, left: 10),
      constraints: const BoxConstraints(minHeight: 52),
      child: CustomPaint(
        painter: _BubblePainter(look),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 110),
          child: Padding(
            // الجسم يبدأ بعد 10 بكسل (مساحة الزخارف العلوية)
            padding: const EdgeInsets.fromLTRB(26, 19, 26, 9),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: look.text),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// رسم الفقاعة: شكل كبسولة بذيل أسفل اليمين، مع تدرج ولمعة وزخارف المظهر
class _BubblePainter extends CustomPainter {
  final _Look look;
  _BubblePainter(this.look);

  // الجسم يبدأ بإزاحة صغيرة من الأعلى (للأذنين والشرارات)، ويترك مساحة للذيل يميناً
  static const double _top = 10;
  static const double _tail = 16;

  Path _bodyPath(Size s) {
    final w = s.width - _tail;
    final h = s.height - _top;
    final r = math.min(h / 2, 22.0);
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, _top, w, h),
        Radius.circular(r),
      ));
    final tail = Path()
      ..moveTo(w - 16, _top + h * 0.55)
      ..quadraticBezierTo(s.width - 2, _top + h * 0.95, s.width - 2, s.height - 2)
      ..quadraticBezierTo(w, s.height - 4, w - 18, _top + h - 6)
      ..close();
    return Path.combine(PathOperation.union, body, tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _bodyPath(size);
    final w = size.width - _tail;
    final h = size.height - _top;

    // وهج خفيف
    canvas.drawPath(
      path,
      Paint()
        ..color = look.glow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // تعبئة متدرجة
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: look.body,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // داخل الفقاعة: لمعة وزخارف مقصوصة بشكلها
    canvas.save();
    canvas.clipPath(path);
    canvas.drawOval(
      Rect.fromLTWH(10, _top + 5, w * 0.38, h * 0.3),
      Paint()..color = look.shine,
    );
    if (look.decos.contains('streaks')) {
      final p = Paint()
        ..color = look.deco.withValues(alpha: 0.18)
        ..strokeWidth = 10;
      for (double x = w * 0.6; x < w; x += 22) {
        canvas.drawLine(Offset(x, _top), Offset(x - h * 0.6, _top + h), p);
      }
    }
    if (look.decos.contains('ribs')) {
      final p = Paint()
        ..color = look.deco
        ..strokeWidth = 2;
      for (double x = 14; x < w - 8; x += 9) {
        canvas.drawLine(Offset(x, _top), Offset(x, size.height), p);
      }
    }
    if (look.decos.contains('sparkle')) {
      _star(canvas, Offset(18, _top + h - 12), 6, look.deco);
      _star(canvas, Offset(w - 16, _top + h * 0.35), 7, look.deco);
      _star(canvas, Offset(w - 10, _top + h - 10), 3.5, look.deco);
    }
    if (look.decos.contains('paw')) {
      final c = Offset(w - 34, _top + h * 0.3);
      final p = Paint()..color = look.deco;
      canvas.drawOval(Rect.fromCenter(center: c, width: 12, height: 10), p);
      for (final d in [
        const Offset(-8, -6),
        const Offset(-3, -10),
        const Offset(3, -10),
        const Offset(8, -6),
      ]) {
        canvas.drawCircle(c + d, 2.6, p);
      }
    }
    canvas.restore();

    // الإطار
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = look.border,
    );

    // زخارف تخرج خارج الجسم
    if (look.decos.contains('burst')) {
      final p = Paint()
        ..color = look.deco
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      const origin = Offset(6, _top + 2);
      for (final a in const [-2.6, -2.1, -1.6]) {
        final dir = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(origin + dir * 2, origin + dir * 11, p);
      }
    }
    if (look.decos.contains('ears')) {
      final ear = Paint()..color = look.body[1];
      final stroke = Paint()
        ..color = look.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      final left = Path()
        ..moveTo(10, _top + 8)
        ..lineTo(18, 0)
        ..lineTo(34, _top + 6)
        ..close();
      final right = Path()
        ..moveTo(w - 34, _top + 6)
        ..lineTo(w - 18, 0)
        ..lineTo(w - 6, _top + 8)
        ..close();
      for (final e in [left, right]) {
        canvas.drawPath(e, ear);
        canvas.drawPath(e, stroke);
      }
    }
    if (look.decos.contains('whiskers')) {
      final p = Paint()
        ..color = look.border
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(4, _top + h * 0.42), Offset(0, _top + h * 0.36), p);
      canvas.drawLine(Offset(4, _top + h * 0.6), Offset(0, _top + h * 0.66), p);
    }
    if (look.decos.contains('tail')) {
      final p = Paint()
        ..color = look.body[2]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()
          ..moveTo(w - 4, _top + h * 0.5)
          ..quadraticBezierTo(size.width + 2, _top + h * 0.1, size.width - 5, _top + h * 0.7),
        p,
      );
    }
  }

  void _star(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter oldDelegate) =>
      oldDelegate.look != look;
}
