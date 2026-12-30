import 'package:firebase_auth/firebase_auth.dart' hide UserInfo;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'account_banners.dart';
import 'follows.dart';
import 'motion.dart';
import 'presence.dart';
import 'profile_widgets.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// معاينة سريعة لملف مستخدم في نافذة صغيرة. لا تُسجَّل كزيارة للملف
Future<void> showProfilePreview(BuildContext context, String uid) async {
  final navigator = Navigator.of(context);
  HapticFeedback.mediumImpact();
  final openFull = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => _ProfilePreview(uid: uid),
    transitionBuilder: (_, animation, __, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
  if (openFull == true && navigator.mounted) {
    navigator.push(fadeScaleRoute(UserProfileScreen(uid: uid)));
  }
}

class _ProfilePreview extends StatefulWidget {
  const _ProfilePreview({required this.uid});

  final String uid;

  @override
  State<_ProfilePreview> createState() => _ProfilePreviewState();
}

class _ProfilePreviewState extends State<_ProfilePreview> {
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';
  late final Stream<int> _followers = watchFollowersCount(widget.uid);
  late final Stream<int> _following = watchFollowingCount(widget.uid);
  late final Stream<DatabaseEvent> _bio =
      FirebaseDatabase.instance.ref('users/${widget.uid}/bio/text').onValue;
  late final Stream<DatabaseEvent> _hidden = FirebaseDatabase.instance
      .ref('hidden_from/$_me/${widget.uid}')
      .onValue;

  Widget _count(Stream<int> stream, String label) {
    return Expanded(
      child: StreamBuilder<int>(
        stream: stream,
        builder: (context, snap) => Column(
          children: [
            SizedBox(
              height: 24,
              child: Center(
                child: snap.hasError
                    ? const Icon(Icons.lock_rounded, size: 17)
                    : Text('${snap.data ?? 0}',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w900)),
              ),
            ),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: Theme.of(context).hintColor)),
          ],
        ),
      ),
    );
  }

  Widget _banner(UserInfo user) {
    // نفس لون الملف الشخصي الكامل
    final hue = (user.uid.hashCode % 360).abs().toDouble();
    return SizedBox(
      height: 120,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 82,
            child: UserBannerLayer(
              id: user.banner,
              fallback: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      HSLColor.fromAHSL(1, hue, 0.70, 0.52).toColor(),
                      HSLColor.fromAHSL(1, (hue + 45) % 360, 0.65, 0.34)
                          .toColor(),
                    ],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surface,
                ),
                child: UserAvatar(
                  user: user,
                  radius: 38,
                  openProfileOnTap: false,
                  previewOnLongPress: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _details(UserInfo user) {
    final hint = Theme.of(context).hintColor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _banner(user),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: NameWithBadge(
            name: user.shownName,
            verified: user.verified, goldVerified: user.goldVerified,
            nameColor: user.nameTint,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        UsernameText(username: user.username),
        if (widget.uid != _me) ...[
          const SizedBox(height: 8),
          PresenceLive(
            uid: widget.uid,
            builder: (context, pres) {
              final online = isOnline(pres);
              return ProfileChip(
                icon: online ? Icons.bolt_rounded : Icons.schedule_rounded,
                text: presenceText(pres),
                color: online ? const Color(0xFF2ECC71) : hint,
              );
            },
          ),
        ],
        StreamBuilder<DatabaseEvent>(
          stream: _bio,
          builder: (context, snap) {
            final text = '${snap.data?.snapshot.value ?? ''}'.trim();
            if (text.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(
                text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.6),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _count(_followers, 'متابع'),
            _count(_following, 'يتابع'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.person_rounded),
            label: const Text('عرض الملف الكامل'),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: SingleChildScrollView(
            child: StreamBuilder<DatabaseEvent>(
              stream: _hidden,
              builder: (context, snap) {
                // ننتظر الرد قبل عرض أي شيء، فقد يكون المستخدم قد حظرني
                if (!snap.hasData && !snap.hasError) {
                  return const SizedBox(
                    height: 160,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.data?.snapshot.exists == true) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('لا يمكنك عرض هذا الحساب',
                        textAlign: TextAlign.center),
                  );
                }
                return UserLive(
                  uid: widget.uid,
                  builder: (context, user) => _details(user),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
