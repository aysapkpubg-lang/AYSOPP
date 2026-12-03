import 'package:flutter/material.dart';

/// علامة التوثيق الزرقاء (ختم متموّج وفيه علامة صح)
class VerifiedBadge extends StatelessWidget {
  final double size;

  const VerifiedBadge({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.verified,
      size: size,
      color: const Color(0xFF1D9BF0),
    );
  }
}

/// شارة باقة البرونز: ميدالية نحاسية بتدرج خفيف
class BronzeBadge extends StatelessWidget {
  final double size;

  const BronzeBadge({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 4,
      height: size + 4,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFD9A066), Color(0xFFA86B35), Color(0xFF6B4020)],
        ),
      ),
      child: Icon(
        Icons.military_tech_rounded,
        size: size - 2,
        color: Colors.white,
      ),
    );
  }
}

/// اسم + الشارة بجانبه.
/// الأولوية: شارة البرونز لأصحاب الباقات ما لم يخفها المستخدم،
/// وإن كانت مخفية أو لا توجد باقة تظهر علامة التوثيق إن كان الحساب موثقاً.
class NameWithBadge extends StatelessWidget {
  final String name;
  final bool verified;
  // رقم الباقة (0 = لا باقة)
  final int tier;
  // true إذا أخفى المستخدم شارة البرونز
  final bool badgeHidden;
  final TextStyle? style;
  final double badgeSize;

  const NameWithBadge({
    super.key,
    required this.name,
    required this.verified,
    this.tier = 0,
    this.badgeHidden = false,
    this.style,
    this.badgeSize = 16,
  });

  bool get _showBronze => tier >= 1 && !badgeHidden;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(name, style: style, overflow: TextOverflow.ellipsis),
        ),
        if (_showBronze) ...[
          const SizedBox(width: 4),
          BronzeBadge(size: badgeSize),
        ] else if (verified) ...[
          const SizedBox(width: 4),
          VerifiedBadge(size: badgeSize),
        ],
      ],
    );
  }
}
