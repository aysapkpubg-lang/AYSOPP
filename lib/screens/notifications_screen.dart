import 'dart:async';

import 'package:flutter/material.dart';
import 'motion.dart';
import 'follows.dart';
import 'message_cleanup.dart';
import 'linkify.dart';
import 'mention_text.dart';
import 'unread.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// لون زر المتابعة (أحمر تيك توك)
const Color _kTikRed = Color(0xFFFE2C55);

/// صندوق الإشعارات بتصميم تيك توك:
/// صف «إشعارات النظام» في الأعلى، ثم قائمة مسطحة بلا بطاقات:
/// صورة المتابِع + اسمه + «بدأ بمتابعتك» + زر رد المتابعة.
/// تحت عنوان «جديد» غير المقروء (بخلفية خفيفة)، وتحت «سابقاً» ما قبله.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // إشعارات المتابعة التي كانت غير مقروءة عند الفتح، لتبقى تحت «جديد» أثناء العرض
  final Set<String> _fresh = {};
  Timer? _tick;
  bool _onlyFollowers = false;

  @override
  void initState() {
    super.initState();
    final follows = Notices.items.value.where((n) => n.isFollow).toList();
    for (final n in follows) {
      if (Notices.isUnread(n.id)) _fresh.add(n.id);
    }
    Notices.markRead(follows.map((n) => n.id));
    // تحديث الوقت وإخفاء المنتهي كل دقيقة
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Widget _header(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: PopupMenuButton<bool>(
            onSelected: (v) => setState(() => _onlyFollowers = v),
            itemBuilder: (_) => const [
              PopupMenuItem<bool>(value: false, child: Text('كل الأنشطة')),
              PopupMenuItem<bool>(value: true, child: Text('المتابعون')),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _onlyFollowers ? 'المتابعون' : 'كل الأنشطة',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.keyboard_arrow_down, size: 22),
              ],
            ),
          ),
        ),
        body: ValueListenableBuilder<List<NoticeData>>(
          valueListenable: Notices.items,
          builder: (context, all, _) {
            final now = ServerClock.now();
            final live = all
                .where((n) => !MessageCleanup.isExpired(n.time, now))
                .toList();
            final follows = live.where((n) => n.isFollow).toList();
            final system = live.where((n) => !n.isFollow).toList();

            // أي متابعة تصل والصفحة مفتوحة تُعلَّم كمقروءة وتبقى تحت «جديد»
            if (follows.any((n) => Notices.isUnread(n.id))) {
              for (final n in follows) {
                if (Notices.isUnread(n.id)) _fresh.add(n.id);
              }
              WidgetsBinding.instance.addPostFrameCallback(
                  (_) => Notices.markRead(follows.map((n) => n.id)));
            }

            final fresh = follows.where((n) => _fresh.contains(n.id)).toList();
            final older = follows.where((n) => !_fresh.contains(n.id)).toList();

            final children = <Widget>[];
            if (!_onlyFollowers) children.add(_SystemRow(system: system));
            if (fresh.isNotEmpty) {
              children.add(_header(context, 'جديد'));
              for (final n in fresh) {
                children.add(_FollowTile(key: ValueKey(n.id), n: n, fresh: true));
              }
            }
            if (older.isNotEmpty) {
              children.add(_header(context, 'سابقاً'));
              for (final n in older) {
                children
                    .add(_FollowTile(key: ValueKey(n.id), n: n, fresh: false));
              }
            }
            if (follows.isEmpty) {
              children.add(Padding(
                padding: const EdgeInsets.only(top: 80),
                child: Column(
                  children: [
                    Icon(Icons.person_add_alt_1_outlined,
                        size: 56, color: Theme.of(context).hintColor),
                    const SizedBox(height: 12),
                    const Text(
                      'لا توجد إشعارات متابعة',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'عندما يتابعك أحد سيظهر هنا',
                      style: TextStyle(
                          fontSize: 13, color: Theme.of(context).hintColor),
                    ),
                  ],
                ),
              ));
            }
            return ListView(children: children);
          },
        ),
      ),
    );
  }
}

/// صف «إشعارات النظام» (تنبيه/تحذير/إشعار/تحديث) مع عدد غير المقروء
class _SystemRow extends StatelessWidget {
  final List<NoticeData> system;

  const _SystemRow({required this.system});

  @override
  Widget build(BuildContext context) {
    final unread = system.where((n) => Notices.isUnread(n.id)).length;
    final last = system.isEmpty ? null : system.first;
    final preview = last == null
        ? 'لا توجد إشعارات'
        : (last.title.isNotEmpty ? last.title : last.text);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        sharedAxisRoute(const _SystemNoticesScreen()),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: Color(0xFF1E88E5),
              child: Icon(Icons.notifications, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إشعارات النظام',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: Theme.of(context).hintColor),
                  ),
                ],
              ),
            ),
            if (unread > 0)
              Container(
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: _kTikRed,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    unreadLabel(unread),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )
            else
              Icon(Icons.chevron_left, color: Theme.of(context).hintColor),
          ],
        ),
      ),
    );
  }
}

/// صف متابعة جديدة: صورة + اسم + «بدأ بمتابعتك» + زر رد المتابعة
class _FollowTile extends StatelessWidget {
  final NoticeData n;
  final bool fresh;

  const _FollowTile({super.key, required this.n, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final uid = n.fromUid!;
    return UserLive(
      uid: uid,
      builder: (context, u) => InkWell(
        onTap: () => openUserProfile(context, uid),
        child: Container(
          color: fresh
              ? Theme.of(context).colorScheme.primary.withOpacity(0.07)
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              UserAvatar(user: u, radius: 26, openProfileOnTap: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameWithBadge(
                      name: u.shownName,
                      verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'بدأ بمتابعتك · ${timeAgo(n.time)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13, color: Theme.of(context).hintColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _FollowBackButton(uid: uid),
            ],
          ),
        ),
      ),
    );
  }
}

/// «رد المتابعة» (أحمر) ← بعد الضغط يصبح «أصدقاء» (رمادي) لأنه يتابعني أصلاً
class _FollowBackButton extends StatefulWidget {
  final String uid;

  const _FollowBackButton({required this.uid});

  @override
  State<_FollowBackButton> createState() => _FollowBackButtonState();
}

class _FollowBackButtonState extends State<_FollowBackButton> {
  bool _busy = false;
  late final Stream<bool> _following = watchIsFollowing(widget.uid);

  Future<void> _followBack() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await followUser(widget.uid);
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _following,
      builder: (context, snap) {
        final following = snap.data == true;
        return Material(
          color: following
              ? Theme.of(context).hintColor.withOpacity(0.18)
              : _kTikRed,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: following || snap.data == null ? null : _followBack,
            child: Container(
              constraints: const BoxConstraints(minWidth: 96),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              alignment: Alignment.center,
              child: Text(
                following ? 'أصدقاء' : 'رد المتابعة',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: following
                      ? Theme.of(context).textTheme.bodyMedium?.color
                      : Colors.white,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// شاشة إشعارات النظام: الإشعارات العامة + الموجّهة (الأحدث أولاً)
class _SystemNoticesScreen extends StatefulWidget {
  const _SystemNoticesScreen();

  @override
  State<_SystemNoticesScreen> createState() => _SystemNoticesScreenState();
}

class _SystemNoticesScreenState extends State<_SystemNoticesScreen> {
  // التي كانت غير مقروءة عند الفتح، لتبقى مميّزة أثناء العرض
  final Set<String> _freshIds = {};
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final sys = Notices.items.value.where((n) => !n.isFollow).toList();
    for (final n in sys) {
      if (Notices.isUnread(n.id)) _freshIds.add(n.id);
    }
    Notices.markRead(sys.map((n) => n.id));
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(centerTitle: true, title: const Text('إشعارات النظام')),
        body: ValueListenableBuilder<List<NoticeData>>(
          valueListenable: Notices.items,
          builder: (context, all, _) {
            final now = ServerClock.now();
            final list = all
                .where((n) =>
                    !n.isFollow && !MessageCleanup.isExpired(n.time, now))
                .toList();
            // أي إشعار يصل والصفحة مفتوحة يُعلَّم كمقروء أيضاً
            if (list.any((n) => Notices.isUnread(n.id))) {
              for (final n in list) {
                if (Notices.isUnread(n.id)) _freshIds.add(n.id);
              }
              WidgetsBinding.instance.addPostFrameCallback(
                  (_) => Notices.markRead(list.map((n) => n.id)));
            }
            if (list.isEmpty) {
              return const Center(child: Text('لا توجد إشعارات'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: list.length,
              itemBuilder: (context, i) =>
                  _NoticeCard(n: list[i], fresh: _freshIds.contains(list[i].id)),
            );
          },
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final NoticeData n;
  final bool fresh;

  const _NoticeCard({required this.n, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final c = n.color;
    return Opacity(
      opacity: fresh ? 1 : 0.6,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withOpacity(fresh ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c, width: fresh ? 2 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(n.icon, color: c, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          n.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: n.type == 'alert'
                                ? Colors.black
                                : Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeAgo(n.time),
                        style: const TextStyle(
                            fontSize: 11, color: Colors.white70),
                      ),
                      const Spacer(),
                      if (fresh)
                        Container(
                          width: 10,
                          height: 10,
                          decoration:
                              BoxDecoration(color: c, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  if (n.title.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    MentionText(
                      n.title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                  const SizedBox(height: 4),
                  linkifiedText(n.text, style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 6),
                  Text(
                    MessageCleanup.remainingText(n.time, ServerClock.now()),
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
