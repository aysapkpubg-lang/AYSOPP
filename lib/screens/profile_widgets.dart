import 'package:flutter/material.dart';
import 'motion.dart';
import 'package:flutter/services.dart';
import 'follow_lists_screen.dart';
import 'follows.dart';
import 'account_banners.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

void _copy(BuildContext context, String text, String label) {
  HapticFeedback.selectionClick();
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('تم نسخ $label'),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
}

/// خلفية وإطار موحّدان لبطاقات صفحة الملف الشخصي
BoxDecoration profileCardDecoration(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: dark ? Colors.white.withOpacity(0.05) : Colors.white,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(
      color: dark
          ? Colors.white.withOpacity(0.08)
          : Colors.black.withOpacity(0.05),
    ),
    boxShadow: dark
        ? null
        : [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
  );
}

/// رأس الملف الشخصي: غلاف متدرج بلون خاص بكل مستخدم، صورة بحلقة ملوّنة،
/// الاسم، @المعرّف، ثم شارات الحالة.
/// [topInset]: ارتفاع الجزء العلوي المحجوز (شريط الحالة وشريط التطبيق)
class ProfileHeader extends StatelessWidget {
  final UserInfo user;
  final double topInset;

  /// علامة صغيرة فوق الصورة (نقطة «متصل» مثلاً)
  final Widget? avatarBadge;

  /// شارات تحت المعرّف (حالة الاتصال، موثّق ...)
  final List<Widget> chips;

  /// عند تمريره يظهر قلم صغير بجانب الاسم لتعديل الملف الشخصي
  final VoidCallback? onEdit;

  const ProfileHeader({
    super.key,
    required this.user,
    required this.topInset,
    this.avatarBadge,
    this.chips = const [],
    this.onEdit,
  });

  Widget _circle(double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withOpacity(opacity),
            width: 18,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const r = 62.0; // نصف قطر الصورة مع الحلقة
    final bannerH = topInset + 110;
    // لون ثابت لكل مستخدم، نفس لون صورته الافتراضية
    final hue = (user.uid.hashCode % 360).abs().toDouble();
    final c1 = HSLColor.fromAHSL(1, hue, 0.70, 0.52).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 45) % 360, 0.65, 0.34).toColor();
    final c3 = HSLColor.fromAHSL(1, (hue + 90) % 360, 0.55, 0.16).toColor();
    final theme = Theme.of(context);
    final hint = theme.hintColor;

    return Column(
      children: [
        SizedBox(
          height: bannerH + r,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: bannerH,
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(40)),
                  child: UserBannerLayer(
                    id: user.banner,
                    fallback: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [c1, c2, c3],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                            top: -60, left: -40, child: _circle(200, 0.08)),
                        Positioned(
                            bottom: -70, right: -30, child: _circle(180, 0.07)),
                        Positioned(
                            top: 50, right: 70, child: _circle(70, 0.06)),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: bannerH - r,
                left: 0,
                right: 0,
                child: Center(
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(colors: [c1, c2, c1]),
                          boxShadow: [
                            BoxShadow(
                              color: c1.withOpacity(0.40),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(3.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.scaffoldBackgroundColor,
                          ),
                          child: UserAvatar(
                            user: user,
                            radius: r - 7,
                            openProfileOnTap: false,
                            previewOnLongPress: false,
                          ),
                        ),
                      ),
                      if (avatarBadge != null)
                        Positioned(bottom: 8, right: 8, child: avatarBadge!),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // الاسم + علامة التوثيق (ضغطة مطوّلة لنسخ الاسم)
        GestureDetector(
          onLongPress: () => _copy(context, user.shownName, 'الاسم'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: NameWithBadge(
                    name: user.shownName,
                    verified: user.verified, goldVerified: user.goldVerified,
                    nameColor: user.nameTint,
                    badgeSize: 22,
                    style:
                        const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                ),
                if (onEdit != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'تعديل الملف الشخصي',
                    visualDensity: VisualDensity.compact,
                    onPressed: onEdit,
                    icon: Icon(Icons.edit_rounded, size: 20, color: hint),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (user.username.isNotEmpty)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _copy(context, '@${user.username}', 'اسم المستخدم'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  Text(
                    '@${user.username}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 15, color: hint),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.copy_rounded, size: 14, color: hint),
                ],
              ),
            ),
          ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: chips,
            ),
          ),
        ],
      ],
    );
  }
}

/// شارة صغيرة ملوّنة (حساب موثّق، أصدقاء، يتابعك ...)
class ProfileChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const ProfileChip({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// بطاقة الأرقام: متابع | يتابع | أصدقاء. الضغط يفتح القائمة المقابلة،
/// وتظهر أيقونة قفل بدل الرقم إن أخفى صاحب الحساب القائمة.
class FollowStatsRow extends StatefulWidget {
  final String uid;

  const FollowStatsRow({super.key, required this.uid});

  @override
  State<FollowStatsRow> createState() => _FollowStatsRowState();
}

class _FollowStatsRowState extends State<FollowStatsRow> {
  late final Stream<int> _followers = watchFollowersCount(widget.uid);
  late final Stream<int> _following = watchFollowingCount(widget.uid);
  late final Stream<int> _friends = watchFriendsCount(widget.uid);

  Widget _stat(Stream<int> stream, String label, int tab) {
    return Expanded(
      child: StreamBuilder<int>(
        stream: stream,
        builder: (context, snap) {
          final hidden = snap.hasError;
          return InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.of(context).push(
              sharedAxisRoute(
                FollowListsScreen(uid: widget.uid, initialTab: tab),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  SizedBox(
                    height: 28,
                    child: Center(
                      child: hidden
                          ? const Icon(Icons.lock_rounded, size: 20)
                          : Text(
                              '${snap.data ?? 0}',
                              style: const TextStyle(
                                  fontSize: 21, fontWeight: FontWeight.w900),
                            ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                        fontSize: 12.5, color: Theme.of(context).hintColor),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final divider = Container(
      width: 1,
      height: 28,
      color: Theme.of(context).hintColor.withOpacity(0.2),
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            children: [
              _stat(_followers, 'متابع', 0),
              divider,
              _stat(_following, 'يتابع', 1),
              divider,
              _stat(_friends, 'أصدقاء', 2),
            ],
          ),
        ),
      ),
    );
  }
}
