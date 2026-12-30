import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'achievements.dart';
import 'social_links.dart';
import 'bio_card.dart';
import 'chat_screen.dart';
import 'edit_profile_screen.dart';
import 'follows.dart';
import 'presence.dart';
import 'contact_aliases.dart';
import 'profile_widgets.dart';
import 'profile_visitors.dart';
import 'reports.dart';
import 'social_actions.dart';
import 'streaks.dart';
import 'user_widgets.dart';

/// يفتح الملف الشخصي لأي مستخدم (يُستخدم في كل مكان في التطبيق)
/// fromChat: فُتح من الدردشة الخاصة مع نفس المستخدم، فزر الرسالة يرجع إليها
void openUserProfile(BuildContext context, String uid, {bool fromChat = false}) {
  Navigator.of(context).push(
    fadeScaleRoute(UserProfileScreen(uid: uid, fromChat: fromChat)),
  );
}

class UserProfileScreen extends StatelessWidget {
  final String uid;
  final bool fromChat;

  const UserProfileScreen({super.key, required this.uid, this.fromChat = false});

  Future<void> _toggleBlock(BuildContext context, String name, bool blocked) async {
    if (!blocked) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('حظر $name؟'),
          content: const Text(
            'لن يستطيع مراسلتك في الخاص ولن يرى حسابك. الجروبات المشتركة لا تتأثر.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حظر'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await setBlocked(uid, !blocked);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تنفيذ الطلب: $e')),
        );
      }
    }
  }

  // خيارات الإبلاغ والحظر في ورقة سفلية
  Future<void> _showOptions(
      BuildContext context, String name, bool blocked) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.badge_rounded, color: Color(0xFF7E57C2)),
                title: Text(ContactAliases.hasAlias(uid)
                    ? 'تعديل الاسم المستعار'
                    : 'اسم مستعار'),
                onTap: () => Navigator.pop(ctx, 'alias'),
              ),
              ListTile(
                leading: const Icon(Icons.flag_rounded, color: Colors.orange),
                title: const Text('إبلاغ عن المستخدم'),
                onTap: () => Navigator.pop(ctx, 'report'),
              ),
              ListTile(
                leading: Icon(
                  blocked ? Icons.lock_open_rounded : Icons.block_rounded,
                  color: blocked ? null : Colors.red,
                ),
                title: Text(
                  blocked ? 'إلغاء الحظر' : 'حظر',
                  style: TextStyle(color: blocked ? null : Colors.red),
                ),
                onTap: () => Navigator.pop(ctx, 'block'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (choice == 'alias') showContactAliasDialog(context, uid, name);
    if (choice == 'report') reportUser(context, uid);
    if (choice == 'block') _toggleBlock(context, name, blocked);
  }

  Widget _menu(BuildContext context, String myUid) {
    return UserLive(
      uid: uid,
      builder: (context, user) => StreamBuilder<DatabaseEvent>(
        stream: FirebaseDatabase.instance.ref('blocks/$myUid/$uid').onSaved,
        builder: (context, snap) {
          final blocked = snap.data?.snapshot.exists == true;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: IconButton(
              tooltip: 'خيارات',
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withOpacity(0.25),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () => _showOptions(context, user.shownName, blocked),
            ),
          );
        },
      ),
    );
  }

  // نقطة خضراء على الصورة عندما يكون متصلاً
  Widget _onlineDot() {
    return PresenceLive(
      uid: uid,
      builder: (context, pres) {
        if (!isOnline(pres)) return const SizedBox.shrink();
        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: const Color(0xFF2ECC71),
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(context).scaffoldBackgroundColor,
              width: 3.5,
            ),
          ),
        );
      },
    );
  }

  Widget _statusChip() {
    return PresenceLive(
      uid: uid,
      builder: (context, pres) {
        final online = isOnline(pres);
        return ProfileChip(
          icon: online ? Icons.bolt_rounded : Icons.schedule_rounded,
          text: presenceText(pres),
          color:
              online ? const Color(0xFF2ECC71) : Theme.of(context).hintColor,
        );
      },
    );
  }

  Widget _content(BuildContext context, String myUid, bool isMe) {
    final topInset = MediaQuery.of(context).padding.top + kToolbarHeight;
    return UserLive(
      uid: uid,
      builder: (context, user) {
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            children: [
              ProfileHeader(
                user: user,
                topInset: topInset,
                avatarBadge: isMe ? null : _onlineDot(),
                chips: [
                  if (!isMe) _statusChip(),
                  if (!isMe) _StreakChip(myUid: myUid, uid: uid),
                  if (user.goldVerified)
                    const ProfileChip(
                      icon: Icons.verified_rounded,
                      text: 'توثيق ذهبي',
                      color: Color(0xFFF5B301),
                    )
                  else if (user.verified)
                    const ProfileChip(
                      icon: Icons.verified_rounded,
                      text: 'حساب موثّق',
                      color: Color(0xFF4D9BE6),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FollowStatsRow(uid: uid),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: isMe
                    ? SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          icon: const Icon(Icons.edit_rounded),
                          label: const Text('تعديل الملف الشخصي'),
                          onPressed: () => Navigator.of(context).push(
                            sharedAxisRoute(const EditProfileScreen()),
                          ),
                        ),
                      )
                    : _OtherActions(
                        uid: uid,
                        myUid: myUid,
                        name: user.shownName,
                        fromChat: fromChat,
                      ),
              ),
              BioCard(key: ValueKey('bio$uid'), uid: uid, editable: isMe),
              SocialLinksCard(
                  key: ValueKey('links$uid'), uid: uid, editable: isMe),
              AchievementsCard(key: ValueKey('ach$uid'), uid: uid),
              if (!isMe) VisitRecorder(key: ValueKey('visit$uid'), uid: uid),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final isMe = myUid == uid;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: Colors.white,
          actions: [
            if (!isMe) _menu(context, myUid),
          ],
        ),
        body: isMe
            ? _content(context, myUid, isMe)
            : StreamBuilder<DatabaseEvent>(
                // إذا حظرني هذا المستخدم لا يُعرض حسابه لي
                stream: FirebaseDatabase.instance
                    .ref('hidden_from/$myUid/$uid')
                    .onSaved,
                builder: (context, snap) {
                  if (snap.data?.snapshot.exists == true) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'لا يمكنك عرض هذا الحساب',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return _content(context, myUid, isMe);
                },
              ),
      ),
    );
  }
}

/// شريحة الستريك مع هذا الشخص بجانب شارة التوثيق.
/// تظهر بنفس شروط شارة المحادثة: بعد 3 أيام متتالية، أو فوراً إن فعّلها المطور.
class _StreakChip extends StatefulWidget {
  final String myUid;
  final String uid;

  const _StreakChip({required this.myUid, required this.uid});

  @override
  State<_StreakChip> createState() => _StreakChipState();
}

class _StreakChipState extends State<_StreakChip> {
  late final String _chatId = ([widget.myUid, widget.uid]..sort()).join('_');
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    StreakClock.ensure();
    // تحديث الحالة كل دقيقة (انقطاع الستريك بمرور الوقت)
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance.ref('streak_allow/$_chatId').onSaved,
      builder: (context, allowSnap) {
        final forced = allowSnap.data?.snapshot.value == true;
        return StreamBuilder<DatabaseEvent>(
          stream: FirebaseDatabase.instance.ref('chat_streaks/$_chatId').onSaved,
          builder: (context, snap) {
            final st = StreakState.from(snap.data?.snapshot.value);
            final now = StreakClock.now();
            if (st == null) return const SizedBox.shrink();
            if (!(st.visible(now) || (forced && st.alive(now)))) {
              return const SizedBox.shrink();
            }
            return ProfileChip(
              icon: Icons.local_fire_department_rounded,
              text: '${st.count} يوم ستريك',
              color: const Color(0xFFFF7A1A),
            );
          },
        );
      },
    );
  }
}

/// أزرار حساب شخص آخر: متابعة/إلغاء المتابعة + رسالة، وشارة العلاقة (أصدقاء / يتابعك)
class _OtherActions extends StatefulWidget {
  final String uid;
  final String myUid;
  final String name;
  final bool fromChat;

  const _OtherActions({
    required this.uid,
    required this.myUid,
    required this.name,
    required this.fromChat,
  });

  @override
  State<_OtherActions> createState() => _OtherActionsState();
}

class _OtherActionsState extends State<_OtherActions> {
  late final Stream<bool> _iFollow = watchIsFollowing(widget.uid);
  late final Stream<DatabaseEvent> _heFollows = FirebaseDatabase.instance
      .ref('following/${widget.uid}/${widget.myUid}')
      .onSaved;
  bool _busy = false;

  Future<void> _toggleFollow(bool following) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (following) {
        await unfollowUser(widget.uid);
      } else {
        await followUser(widget.uid);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تنفيذ الطلب: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message() {
    if (widget.fromChat) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).push(
      sharedAxisRoute(
        ChatScreen(otherUid: widget.uid, otherName: widget.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
    const size = Size.fromHeight(52);
    const textStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w800);
    return StreamBuilder<bool>(
      stream: _iFollow,
      builder: (context, a) {
        final following = a.data == true;
        return StreamBuilder<DatabaseEvent>(
          stream: _heFollows,
          builder: (context, b) {
            final heFollows = b.data?.snapshot.exists == true;
            return Column(
              children: [
                // العلاقة: أصدقاء إن تابعنا بعضنا، أو «يتابعك» فقط
                if (heFollows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: following
                        ? const ProfileChip(
                            icon: Icons.people_alt_rounded,
                            text: 'أصدقاء',
                            color: Color(0xFF2ECC71),
                          )
                        : ProfileChip(
                            icon: Icons.person_rounded,
                            text: 'يتابعك',
                            color: Theme.of(context).hintColor,
                          ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: following
                          ? OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: size,
                                shape: shape,
                                textStyle: textStyle,
                              ),
                              icon: const Icon(Icons.how_to_reg_rounded),
                              label: const Text('إلغاء المتابعة'),
                              onPressed:
                                  _busy ? null : () => _toggleFollow(true),
                            )
                          : FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: size,
                                shape: shape,
                                textStyle: textStyle,
                              ),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: Text(heFollows ? 'رد المتابعة' : 'متابعة'),
                              onPressed:
                                  _busy ? null : () => _toggleFollow(false),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: size,
                          shape: shape,
                          textStyle: textStyle,
                        ),
                        icon: const Icon(Icons.forum_rounded),
                        label: const Text('رسالة'),
                        onPressed: _message,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}
