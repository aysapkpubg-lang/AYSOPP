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

/// شارة الباقة بجانب الاسم: برونز، بريميوم (ذهبية)، بريميوم بلس (جليدية)
class TierBadge extends StatelessWidget {
  final int tier;
  final double size;

  const TierBadge({super.key, required this.tier, this.size = 16});

  Color get _color {
    switch (tier) {
      case 1:
        return const Color(0xFFCD8B4A); // برونز
      case 2:
        return const Color(0xFFF2B705); // بريميوم ذهبي
      default:
        return const Color(0xFF2F86C8); // بريميوم بلس وما فوق
    }
  }

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.workspace_premium, size: size, color: _color);
  }
}

/// اسم + علامة التوثيق بجانبه إن كان الحساب موثقاً.
/// إن كان للحساب باقة ولم يُخفِ شارتها تظهر شارة الباقة، وإلا تظهر علامة التوثيق.
class NameWithBadge extends StatelessWidget {
  final String name;
  final bool verified;
  final TextStyle? style;
  final double badgeSize;
  // لون الاسم الممنوح من المشرف، null = اللون الافتراضي للنص
  final Color? nameColor;
  // مستوى الباقة (0 = بدون باقة)
  final int tier;
  // المستخدم أخفى شارة الباقة
  final bool badgeHidden;

  const NameWithBadge({
    super.key,
    required this.name,
    required this.verified,
    this.style,
    this.badgeSize = 16,
    this.nameColor,
    this.tier = 0,
    this.badgeHidden = false,
  });

  @override
  Widget build(BuildContext context) {
    final showTier = tier >= 1 && !badgeHidden;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            name,
            style: nameColor == null
                ? style
                : (style ?? const TextStyle()).copyWith(color: nameColor),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (showTier) ...[
          const SizedBox(width: 4),
          TierBadge(tier: tier, size: badgeSize),
        ] else if (verified) ...[
          const SizedBox(width: 4),
          VerifiedBadge(size: badgeSize),
        ],
      ],
    );
  }
}
