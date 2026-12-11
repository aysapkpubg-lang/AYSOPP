import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// الفقاعة الثلجية: زجاج أزرق فاتح كأنه مغطى بالصقيع، بحافة بيضاء ولمعة خفيفة.
/// تُمنح من المشرف فقط (user_luxury_bubbles/<uid>/icy).
class IcyBubbleFrame extends StatelessWidget {
  final Widget child;

  const IcyBubbleFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(26));
    return Container(
      margin: const EdgeInsets.only(top: 10, left: 10),
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFBFEFF),
            Color(0xFFCDEFFF),
            Color(0xFF8ED2F7),
            Color(0xFF5BB3EB),
          ],
          stops: [0.0, 0.35, 0.75, 1.0],
        ),
        border: Border.all(color: const Color(0xFFEFFBFF), width: 1.4),
        boxShadow: const [
          BoxShadow(color: Color(0x663AA0FF), blurRadius: 16, spreadRadius: 1),
          BoxShadow(color: Color(0x33FFFFFF), blurRadius: 4, offset: Offset(-1, -1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            // بلورات الصقيع الثابتة على سطح الفقاعة
            const Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _FrostPainter()),
              ),
            ),
            // لمعة علوية كأنها سطح جليد لامع
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 14,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.75),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Color(0xFF0A2540)),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بلورات صقيع ثابتة في زوايا الفقاعة ونقاط ثلج صغيرة مبعثرة
class _FrostPainter extends CustomPainter {
  const _FrostPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    void crystal(Offset c, double r) {
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        final dir = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(c, c + dir * r, line);
        final mid = c + dir * (r * 0.55);
        for (final side in [-0.5, 0.5]) {
          final b = a + side;
          canvas.drawLine(
            mid,
            mid + Offset(math.cos(b), math.sin(b)) * (r * 0.3),
            line,
          );
        }
      }
    }

    crystal(Offset(size.width - 14, 12), 9);
    crystal(Offset(12, size.height - 10), 7);

    final dot = Paint()..color = Colors.white.withValues(alpha: 0.5);
    final rnd = math.Random(7);
    for (var i = 0; i < 18; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        0.7 + rnd.nextDouble() * 0.9,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FrostPainter oldDelegate) => false;
}

/// تأثير إرسال الفقاعة الثلجية: موجة صقيع تعبر الفقاعة من اليمين إلى اليسار،
/// وشظايا بلورية تنطلق من الحافة اليمنى وتتلاشى نحو اليسار.
/// يُشغَّل مرة واحدة لكل رسالة جديدة، ويحترم «تقليل الحركة».
class IcySendEffect extends StatefulWidget {
  /// المرسل بباقة تسمح بالفقاعة الثلجية
  final bool active;

  /// الرسالة وصلت للتو
  final bool fresh;
  final Widget child;

  const IcySendEffect({
    super.key,
    required this.active,
    required this.fresh,
    required this.child,
  });

  @override
  State<IcySendEffect> createState() => _IcySendEffectState();
}

class _IcySendEffectState extends State<IcySendEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final _IcyShards _shards =
      _IcyShards(DateTime.now().microsecondsSinceEpoch);
  bool _played = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePlay());
  }

  @override
  void didUpdateWidget(covariant IcySendEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybePlay();
  }

  void _maybePlay() {
    if (!mounted || _played) return;
    if (!widget.active || !widget.fresh) return;
    _played = true;
    // قراءة مباشرة من المنصة: لا تسجّل اعتماداً على شجرة الويدجت خارج البناء
    final reduceMotion = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (reduceMotion) return;
    HapticFeedback.mediumImpact();
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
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
            child!,
            if (playing)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _IcySendPainter(t, _shards),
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

/// وميض نجمي يلمع على سطح الفقاعة بعد مرور الموجة
class _Glint {
  final double xFrac;
  final double yFrac;
  final double delay;
  final double size;

  const _Glint(this.xFrac, this.yFrac, this.delay, this.size);
}

class _IcyShard {
  final double yFrac;
  final double delay;
  final double dur;
  final double travel;
  final double size;
  final double rot;
  final double phase;

  const _IcyShard(
    this.yFrac,
    this.delay,
    this.dur,
    this.travel,
    this.size,
    this.rot,
    this.phase,
  );
}

/// الشظايا تُولَّد مرة واحدة لكل رسالة، والرسم يقرأها فقط
class _IcyShards {
  final List<_IcyShard> items;

  final List<_Glint> glints;

  _IcyShards(int seed)
      : items = _generate(seed),
        glints = _generateGlints(seed);

  static List<_Glint> _generateGlints(int seed) {
    final r = math.Random(seed ^ 0x5F3759DF);
    return [
      for (var i = 0; i < 6; i++)
        _Glint(
          0.08 + r.nextDouble() * 0.84,
          0.15 + r.nextDouble() * 0.70,
          0.25 + r.nextDouble() * 0.40,
          3.5 + r.nextDouble() * 3.5,
        ),
    ];
  }

  static List<_IcyShard> _generate(int seed) {
    final r = math.Random(seed);
    return [
      for (var i = 0; i < 22; i++)
        _IcyShard(
          r.nextDouble(),
          0.02 + r.nextDouble() * 0.30,
          0.35 + r.nextDouble() * 0.30,
          0.25 + r.nextDouble() * 0.55,
          2.5 + r.nextDouble() * 3.0,
          r.nextDouble() * 6.28,
          r.nextDouble() * 6.28,
        ),
    ];
  }
}

class _IcySendPainter extends CustomPainter {
  final double t;
  final _IcyShards shards;

  _IcySendPainter(this.t, this.shards);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rr = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(26.0, h / 2)),
    );

    // موجة الصقيع: حافة حادة تعبر من اليمين إلى اليسار وتترك خلفها طبقة شفافة
    final wp = (t / 0.55).clamp(0.0, 1.0);
    if (wp > 0 && wp < 1) {
      final a = math.sin(math.pi * wp);
      final front = w * (1.15 - 1.35 * Curves.easeInOut.transform(wp));
      final frost = Rect.fromLTWH(front, 0, w * 1.2, h);
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(
        frost,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Color.fromARGB((150 * a).round(), 230, 248, 255),
              const Color(0x00E6F8FF),
            ],
          ).createShader(frost),
      );
      canvas.drawLine(
        Offset(front, 0),
        Offset(front, h),
        Paint()
          ..strokeWidth = 1.6
          ..color = Colors.white.withValues(alpha: 0.85 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      canvas.restore();
    }

    // وهج أزرق ثلجي يتوهج ثم يخفت
    final f = t < 0.2 ? t / 0.2 : (1 - (t - 0.2) / 0.5).clamp(0.0, 1.0);
    if (f > 0) {
      canvas.drawRRect(
        rr.inflate(3),
        Paint()
          ..color = Color.fromARGB((120 * f).round(), 120, 200, 255)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = Color.fromARGB((220 * f).round(), 255, 255, 255),
      );
    }

    // شظايا بلورية تنطلق من الحافة اليمنى نحو اليسار وتدور وتتلاشى
    final sz = (h / 52).clamp(0.6, 1.4).toDouble();
    for (final s in shards.items) {
      final p = (t - s.delay) / s.dur;
      if (p <= 0 || p >= 1) continue;
      final e = Curves.easeOutCubic.transform(p);
      final pos = Offset(
        w * (1.02 - s.travel * e),
        h * s.yFrac + math.sin(p * 6.28 + s.phase) * h * 0.04,
      );
      final alpha = (255 * (1 - p * p)).round();
      final len = s.size * sz;
      final path = Path()
        ..moveTo(0, -len)
        ..lineTo(len * 0.55, 0)
        ..lineTo(0, len)
        ..lineTo(-len * 0.55, 0)
        ..close();
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(s.rot + p * 1.4);
      canvas.drawPath(
        path,
        Paint()..color = Color.fromARGB(alpha, 255, 255, 255),
      );
      canvas.restore();
    }

    // وميضات نجمية فاخرة تلمع على سطح الفقاعة بعد مرور الموجة
    for (final g in shards.glints) {
      final p = (t - g.delay) / 0.3;
      if (p <= 0 || p >= 1) continue;
      final s = math.sin(math.pi * p);
      final c = Offset(w * g.xFrac, h * g.yFrac);
      final len = g.size * s;
      final star = Path()
        ..moveTo(c.dx, c.dy - len)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + len, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + len)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - len, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - len)
        ..close();
      canvas.drawPath(
        star,
        Paint()..color = Colors.white.withValues(alpha: 0.95 * s),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IcySendPainter oldDelegate) =>
      oldDelegate.t != t;
}
