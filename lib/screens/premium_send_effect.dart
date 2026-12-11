import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// المدة التي تُعدّ فيها الرسالة «جديدة» ويُشغَّل لها التأثير.
const int kPremiumEffectFreshMs = 6000;

/// هل وصلت الرسالة للتو؟ الرسائل القديمة لا يتكرر لها التأثير عند التمرير أو إعادة الفتح.
/// [nowMs] هو وقت الخادم التقديري. وقت غير مكتمل (رسالة قيد الإرسال) يُعدّ جديداً.
bool isFreshMessage(Object? time, int nowMs) {
  if (time is! int) return true;
  return nowMs - time < kPremiumEffectFreshMs;
}

/// تأثير إرسال خاص بأعضاء بريميوم: ومضة ذهبية، موجات، شرارات وجزيئات حول الرسالة.
/// يُحسب من باقة المرسل نفسها عند كل المشاركين، فيراه الجميع دون كتابة أي بيانات إضافية.
/// يُشغَّل مرة واحدة لكل رسالة جديدة، ولا يُغيّر شكل الفقاعة نفسها بعد انتهائه.
class PremiumSendEffect extends StatefulWidget {
  /// المرسل عضو بريميوم أو أعلى
  final bool active;

  /// الرسالة وصلت للتو
  final bool fresh;
  final Widget child;

  const PremiumSendEffect({
    super.key,
    required this.active,
    required this.fresh,
    required this.child,
  });

  @override
  State<PremiumSendEffect> createState() => _PremiumSendEffectState();
}

class _PremiumSendEffectState extends State<PremiumSendEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  late final _GoldBurst _burst =
      _GoldBurst(DateTime.now().microsecondsSinceEpoch);
  bool _played = false;

  @override
  void initState() {
    super.initState();
    // الباقة قد تصل بعد أول بناء، لذلك نفحص بعد الإطار وعند كل تحديث
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePlay());
  }

  @override
  void didUpdateWidget(covariant PremiumSendEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybePlay();
  }

  void _maybePlay() {
    if (!mounted || _played) return;
    if (!widget.active || !widget.fresh) return;
    _played = true;
    // قراءة مباشرة من المنصة: لا تسجّل اعتماداً على شجرة الويدجت خارج البناء
    final reduceMotion =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (reduceMotion) return;
    HapticFeedback.lightImpact();
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// نبضة الفقاعة: تبدأ أصغر قليلاً، تقفز للأمام مع الومضة، ثم تستقر
  double _popScale(double t) {
    if (t < 0.07) {
      return 0.95 + 0.12 * Curves.easeOut.transform(t / 0.07);
    }
    if (t < 0.30) {
      return 1.07 - 0.07 * Curves.easeInOut.transform((t - 0.07) / 0.23);
    }
    return 1.0;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        final playing = t > 0.0 && t < 1.0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.scale(
              scale: playing ? _popScale(t) : 1.0,
              child: child,
            ),
            if (playing)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _GoldBurstPainter(t, _burst),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Spark {
  final double angle;
  final double dist;
  final double delay;
  final double dur;
  final double len;
  final double width;

  const _Spark(this.angle, this.dist, this.delay, this.dur, this.len, this.width);
}

class _Mote {
  final double angle;
  final double radial;
  final double start;
  final double life;
  final double size;
  final double drift;
  final double sway;
  final double phase;
  final double warm;
  final bool star;

  const _Mote({
    required this.angle,
    required this.radial,
    required this.start,
    required this.life,
    required this.size,
    required this.drift,
    required this.sway,
    required this.phase,
    required this.warm,
    required this.star,
  });
}

/// عناصر التأثير تُولَّد مرة واحدة لكل رسالة، والرسم يقرأها فقط
class _GoldBurst {
  final List<_Spark> sparks;
  final List<_Mote> motes;

  _GoldBurst._(this.sparks, this.motes);

  factory _GoldBurst(int seed) {
    final r = math.Random(seed);

    const sparkCount = 18;
    final sparks = <_Spark>[
      for (int i = 0; i < sparkCount; i++)
        _Spark(
          (i + r.nextDouble() * 0.8) / sparkCount * 2 * math.pi,
          20 + r.nextDouble() * 44,
          r.nextDouble() * 0.12,
          0.35 + r.nextDouble() * 0.30,
          8 + r.nextDouble() * 10,
          1.1 + r.nextDouble() * 1.2,
        ),
    ];

    const moteCount = 30;
    final motes = <_Mote>[
      for (int i = 0; i < moteCount; i++)
        _Mote(
          angle: r.nextDouble() * 2 * math.pi,
          radial: 1.02 + r.nextDouble() * 0.38,
          start: 0.08 + r.nextDouble() * 0.42,
          life: 0.38 + r.nextDouble() * 0.14,
          size: 1.2 + r.nextDouble() * 2.2,
          drift: 14 + r.nextDouble() * 28,
          sway: 2 + r.nextDouble() * 5,
          phase: r.nextDouble() * 2 * math.pi,
          warm: r.nextDouble(),
          star: r.nextDouble() < 0.35,
        ),
    ];
    return _GoldBurst._(sparks, motes);
  }
}

// يقرّب الإهليلج من شكل المستطيل الدائري حتى تخرج الشرارات من حواف الفقاعة
double _boxy(double v) => v.sign * math.pow(v.abs(), 0.4).toDouble();

class _GoldBurstPainter extends CustomPainter {
  final double t;
  final _GoldBurst burst;

  _GoldBurstPainter(this.t, this.burst);

  static const Color _gold = Color(0xFFFFC94D);
  static const Color _paleGold = Color(0xFFFFF4C2);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = math.min(18.0, size.height / 2);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    _flash(canvas, rr);
    _ring(canvas, rr, 0.03, 0.50, 44);
    _ring(canvas, rr, 0.14, 0.55, 64);
    _sheen(canvas, size, rr);
    _sparks(canvas, size);
    _motes(canvas, size);
  }

  // الومضة: توهج ذهبي يتسع بسرعة ثم يخفت، مع إطار ساخن على حافة الفقاعة
  void _flash(Canvas canvas, RRect rr) {
    final f = t < 0.06 ? t / 0.06 : (1 - (t - 0.06) / 0.34).clamp(0.0, 1.0);
    if (f <= 0) return;
    final e = Curves.easeOut.transform((t / 0.4).clamp(0.0, 1.0));

    canvas.drawRRect(
      rr.inflate(8 + 22 * e),
      Paint()
        ..color = Color.fromARGB((150 * f).round(), 255, 205, 80)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawRRect(
      rr.inflate(2),
      Paint()
        ..color = Color.fromARGB((110 * f).round(), 255, 248, 220)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Color.fromARGB((235 * f).round(), 255, 224, 138),
    );
  }

  // موجة صدمة تتوسع حول الفقاعة وتتلاشى
  void _ring(Canvas canvas, RRect rr, double start, double span, double grow) {
    final p = (t - start) / span;
    if (p <= 0 || p >= 1) return;
    final e = Curves.easeOutCubic.transform(p);
    canvas.drawRRect(
      rr.inflate(4 + grow * e),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 + 2.6 * (1 - p)
        ..color = Color.fromARGB((230 * (1 - p)).round(), 255, 214, 102),
    );
  }

  // لمعة مائلة تعبر الفقاعة مرة واحدة
  void _sheen(Canvas canvas, Size size, RRect rr) {
    final p = (t - 0.08) / 0.40;
    if (p <= 0 || p >= 1) return;
    final a = math.sin(math.pi * p);
    final cx = size.width * (-0.2 + 1.4 * p);
    final band = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 0.20 + 14,
      height: size.height * 2.4,
    );
    canvas.save();
    canvas.clipRRect(rr);
    canvas.translate(cx, size.height / 2);
    canvas.rotate(-0.5);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0x00FFE9A8),
            Color.fromARGB((120 * a).round(), 255, 236, 170),
            const Color(0x00FFE9A8),
          ],
        ).createShader(band),
    );
    canvas.restore();
  }

  // شرارات خطية تنطلق من حواف الفقاعة وتتباطأ ثم تخبو
  void _sparks(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rx = size.width / 2;
    final ry = size.height / 2;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final dot = Paint();

    for (final s in burst.sparks) {
      final p = (t - s.delay) / s.dur;
      if (p <= 0 || p >= 1) continue;
      final cs = math.cos(s.angle);
      final sn = math.sin(s.angle);
      final dir = Offset(cs, sn);
      final origin = c + Offset(_boxy(cs) * rx, _boxy(sn) * ry);
      final e = Curves.easeOutCubic.transform(p);
      final head = origin + dir * (s.dist * e);
      final tail = head - dir * (s.len * (1 - p) + 2);
      final alpha = (255 * (1 - p * p)).round();

      paint
        ..strokeWidth = s.width * (1 - 0.5 * p)
        ..color = Color.lerp(Colors.white, _gold, p)!.withAlpha(alpha);
      canvas.drawLine(tail, head, paint);

      dot.color = Colors.white.withAlpha(alpha);
      canvas.drawCircle(head, 1.4 * (1 - p) + 0.6, dot);
    }
  }

  // جزيئات ذهبية (نقاط ونجوم صغيرة) تطفو حول الفقاعة وتتلألأ
  void _motes(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rx = size.width / 2;
    final ry = size.height / 2;
    final fill = Paint();
    final glow = Paint();

    for (final m in burst.motes) {
      final p = (t - m.start) / m.life;
      if (p <= 0 || p >= 1) continue;
      final cs = math.cos(m.angle);
      final sn = math.sin(m.angle);
      final e = Curves.easeOut.transform(p);

      final pos = c +
          Offset(
            _boxy(cs) * (rx * m.radial + 6) +
                math.sin(m.phase + p * 6) * m.sway,
            _boxy(sn) * (ry * m.radial + 6) - m.drift * e,
          );

      final twinkle = 0.65 + 0.35 * math.sin(p * 18 + m.phase);
      final a = (math.sin(math.pi * p) * twinkle).clamp(0.0, 1.0);
      if (a <= 0.01) continue;
      final color = Color.lerp(_paleGold, _gold, m.warm)!;

      glow.color = color.withAlpha((70 * a).round());
      canvas.drawCircle(pos, m.size * 2.3, glow);

      fill.color = color.withAlpha((255 * a).round());
      if (m.star) {
        canvas.drawPath(_star(pos, m.size * 2.1), fill);
      } else {
        canvas.drawCircle(pos, m.size, fill);
      }
    }
  }

  // نجمة لمعان رباعية الرؤوس
  Path _star(Offset o, double r) => Path()
    ..moveTo(o.dx, o.dy - r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r)
    ..close();

  @override
  bool shouldRepaint(covariant _GoldBurstPainter oldDelegate) =>
      oldDelegate.t != t;
}
