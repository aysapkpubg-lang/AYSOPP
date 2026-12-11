import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'snow_village_banner.dart';

/// بانر الحساب: الصورة العريضة أعلى صفحتك الشخصية. يراه كل من يفتح ملفك.
/// المفتاح هو القيمة المحفوظة في user_banner/{uid}.
/// لإضافة بانر جديد: أضف معرّفه في قواعد Firebase، ثم هنا وفي [AccountBannerPainter].
class _BannerInfo {
  final String id;
  final String name;
  // أقل مستوى باقة مطلوب، واسمها للرسالة عند القفل
  final int minTier;
  final String tierName;

  const _BannerInfo({
    required this.id,
    required this.name,
    this.minTier = 1,
    this.tierName = 'برونز',
  });
}

const List<_BannerInfo> _banners = [
  _BannerInfo(id: 'night_stars', name: 'ليل النجوم'),
  _BannerInfo(id: 'aurora', name: 'شفق قطبي'),
  _BannerInfo(
    id: 'snow_village',
    name: 'قرية ثلجية',
    minTier: 3,
    tierName: 'بريميوم بلس',
  ),
];

/// يرسم البانر بحسب معرّفه. المعرّف غير المعروف يُرسم بتدرج كحلي هادئ.
class AccountBannerPainter extends CustomPainter {
  final String id;

  const AccountBannerPainter(this.id);

  void _base(Canvas canvas, Rect rect, List<Color> colors) {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect),
    );
  }

  void _paintStars(Canvas canvas, Size size) {
    _base(canvas, Offset.zero & size, const [
      Color(0xFF0A1330),
      Color(0xFF070D22),
      Color(0xFF03060F),
    ]);

    // نفس البذرة دائماً حتى تبقى النجوم في أماكنها
    final rnd = math.Random(7);
    final dot = Paint();
    final count = ((size.width * size.height) / 1800).clamp(30, 160).toInt();
    for (var i = 0; i < count; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = 0.4 + rnd.nextDouble() * 1.0;
      dot.color = Colors.white.withValues(alpha: 0.25 + rnd.nextDouble() * 0.6);
      canvas.drawCircle(p, r, dot);
    }

    // بضع نجوم لامعة بهالة ناعمة
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (var i = 0; i < 6; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.85);
      glow.color = const Color(0xFFBFD4FF).withValues(alpha: 0.55);
      canvas.drawCircle(p, 2.6, glow);
      dot.color = Colors.white;
      canvas.drawCircle(p, 1.3, dot);
    }
  }

  void _paintAurora(Canvas canvas, Size size) {
    _base(canvas, Offset.zero & size, const [
      Color(0xFF04111F),
      Color(0xFF061A2A),
      Color(0xFF050A16),
    ]);

    final w = size.width;
    final h = size.height;
    // البانر عريض وقليل الارتفاع، فنقيس السماكة والتمويه على ارتفاعه
    final s = (h / 200).clamp(0.4, 1.4);
    final bands = [
      (const Color(0x6630E0A0), 0.30, 46.0),
      (const Color(0x5540B8FF), 0.45, 40.0),
      (const Color(0x556C4DFF), 0.62, 50.0),
    ];
    for (final (color, y, width) in bands) {
      final path = Path()
        ..moveTo(-w * 0.1, h * y)
        ..cubicTo(w * 0.25, h * (y - 0.22), w * 0.6, h * (y + 0.25), w * 1.1, h * (y - 0.08));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * s
          ..strokeCap = StrokeCap.round
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 22 * s),
      );
    }

    // نجوم خفيفة في الأعلى
    final rnd = math.Random(11);
    final dot = Paint();
    for (var i = 0; i < 34; i++) {
      final p = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.6);
      dot.color = Colors.white.withValues(alpha: 0.15 + rnd.nextDouble() * 0.4);
      canvas.drawCircle(p, 0.4 + rnd.nextDouble() * 0.8, dot);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    switch (id) {
      case 'night_stars':
        _paintStars(canvas, size);
      case 'aurora':
        _paintAurora(canvas, size);
      default:
        _base(canvas, Offset.zero & size, const [
          Color(0xFF0C1B36),
          Color(0xFF081226),
          Color(0xFF050A16),
        ]);
    }
  }

  @override
  bool shouldRepaint(covariant AccountBannerPainter oldDelegate) =>
      oldDelegate.id != id;
}

/// يعرض بانر المستخدم إن اختار واحداً ([id])، وإلا يعرض [fallback] (الغلاف الافتراضي).
class UserBannerLayer extends StatelessWidget {
  final String? id;
  final Widget fallback;

  const UserBannerLayer({super.key, required this.id, required this.fallback});

  @override
  Widget build(BuildContext context) {
    final bannerId = id;
    if (bannerId == null) return fallback;
    if (bannerId == 'snow_village') {
      return const SizedBox.expand(child: SnowVillageBanner());
    }
    return RepaintBoundary(
      child: SizedBox.expand(
        child: CustomPaint(painter: AccountBannerPainter(bannerId)),
      ),
    );
  }
}

Widget _preview(String id, double width, double height) => ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: id == 'snow_village'
            ? const SnowVillageBanner()
            : CustomPaint(painter: AccountBannerPainter(id)),
      ),
    );

class AccountBannersScreen extends StatelessWidget {
  const AccountBannersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final tierRef = FirebaseDatabase.instance.ref('users/$uid/tier');
    final bannerRef = FirebaseDatabase.instance.ref('user_banner/$uid');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('بانر الحساب')),
        body: StreamBuilder<DatabaseEvent>(
          stream: tierRef.onValue,
          builder: (context, tSnap) {
            final tierValue = tSnap.data?.snapshot.value;
            final tier = tierValue is num ? tierValue.toInt() : 0;

            return StreamBuilder<DatabaseEvent>(
              stream: bannerRef.onValue,
              builder: (context, bSnap) {
                final active = bSnap.data?.snapshot.value as String?;

                if (tier < 1) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'بانر الحساب متاح لأصحاب الباقات فقط',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'اختر بانراً يظهر أعلى صفحتك الشخصية لكل من يزورها. '
                        'يمكن تفعيل بانر واحد فقط.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                    for (final b in _banners)
                      _BannerCard(
                        name: b.name,
                        isActive: active == b.id,
                        locked: tier < b.minTier,
                        preview: LayoutBuilder(
                          builder: (context, c) =>
                              _preview(b.id, c.maxWidth, 96),
                        ),
                        onTap: () {
                          if (tier < b.minTier) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'هذا البانر يتطلب باقة ${b.tierName} أو أعلى',
                                ),
                              ),
                            );
                            return;
                          }
                          _previewBanner(
                            context,
                            b,
                            isActive: active == b.id,
                            bannerRef: bannerRef,
                          );
                        },
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// معاينة البانر قبل تطبيقه: تظهر في نافذة سفلية مع زري "تطبيق" و"إلغاء"
Future<void> _previewBanner(
  BuildContext context,
  _BannerInfo banner, {
  required bool isActive,
  required DatabaseReference bannerRef,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                banner.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, c) => _preview(banner.id, c.maxWidth, 140),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: Text(isActive ? 'إزالة' : 'تطبيق'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    if (isActive) {
      await bannerRef.remove();
    } else {
      await bannerRef.set(banner.id);
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تغيير البانر: $e')),
      );
    }
  }
}

class _BannerCard extends StatelessWidget {
  final String name;
  final bool isActive;
  final bool locked;
  final Widget preview;
  final VoidCallback onTap;

  const _BannerCard({
    required this.name,
    required this.isActive,
    required this.preview,
    required this.onTap,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isActive ? BorderSide(color: primary, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Opacity(opacity: locked ? 0.55 : 1, child: preview),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Icon(
                    locked
                        ? Icons.lock_rounded
                        : (isActive
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined),
                    color: isActive && !locked ? primary : Colors.grey,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
