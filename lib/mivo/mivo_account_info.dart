import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../mevo/mivo_follow_lists_screen.dart';
import 'mivo_avatar_view.dart';
import 'mivo_firebase.dart';
import 'mivo_follows.dart';
import 'mivo_privacy.dart';

/// مسار بيانات مستخدم ميفو: حسابي يُقرأ من الملف الخاص (مسموح لصاحبه)،
/// وحسابات الآخرين من النسخة العامة.
String mivoProfilePath(String uid) => uid == MivoFirebase.currentUid
    ? 'mivo_users/$uid'
    : 'mivo_public_users/$uid';

/// بيانات مستخدم ميفو: من الملف الشخصي المناسب فقط.
class MivoProfile {
  const MivoProfile({
    required this.uid,
    this.name = '',
    this.username = '',
    this.avatarKey = '',
    this.avatarUpdatedAt,
  });

  final String uid;
  final String name;
  final String username;
  final String avatarKey;
  final int? avatarUpdatedAt;

  String get shownName => name.isNotEmpty ? name : username;
}

/// تحميل ملفات ميفو الشخصية مع تخزينها مؤقتاً لتجنّب قراءتها مراراً.
class MivoProfiles {
  static final Map<String, MivoProfile> _cache = {};

  static Future<MivoProfile> fetch(String uid) async {
    final cached = _cache[uid];
    if (cached != null) return cached;
    await MivoFirebase.init();
    final snap = await MivoFirebase.db!.ref(mivoProfilePath(uid)).get();
    final raw = snap.value;
    final data = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    final profile = MivoProfile(
      uid: uid,
      name: (data['name'] ?? '').toString(),
      username: (data['username'] ?? '').toString(),
      avatarKey: (data['avatarKey'] ?? '').toString(),
      avatarUpdatedAt: data['avatarUpdatedAt'] is num
          ? (data['avatarUpdatedAt'] as num).toInt()
          : null,
    );
    _cache[uid] = profile;
    return profile;
  }
}

/// صورة المستخدم من ميفو، وتظهر الحرف الأول من الاسم عند غياب الصورة.
class MivoAvatar extends StatelessWidget {
  const MivoAvatar({super.key, required this.profile, this.radius = 20});

  final MivoProfile? profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return MivoAvatarView(
      name: profile?.shownName ?? '',
      avatarKey: profile?.avatarKey ?? '',
      avatarUpdatedAt: profile?.avatarUpdatedAt,
      radius: radius,
    );
  }
}

/// اسم المستخدم وـ@يوزره في ميفو.
/// بدون [uid] يعرض حساب ميفو المسجَّل حالياً.
class MivoAccountInfo extends StatelessWidget {
  const MivoAccountInfo({super.key, this.uid});

  final String? uid;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: MivoFirebase.init(),
      builder: (context, initSnap) {
        if (initSnap.connectionState != ConnectionState.done) {
          return const SizedBox(height: 240); // يمنع قفزة المحتوى
        }
        final targetUid = uid ?? MivoFirebase.currentUid;
        if (targetUid == null) return const SizedBox.shrink();
        return StreamBuilder<DatabaseEvent>(
          stream: MivoFirebase.db!.ref(mivoProfilePath(targetUid)).onValue,
          builder: (context, snap) {
            final raw = snap.data?.snapshot.value;
            final data = raw is Map
                ? Map<String, dynamic>.from(raw)
                : <String, dynamic>{};
            final name = (data['name'] ?? '').toString();
            final username = (data['username'] ?? '').toString();
            final avatarKey = (data['avatarKey'] ?? '').toString();
            final avatarUpdatedAt = data['avatarUpdatedAt'] is num
                ? (data['avatarUpdatedAt'] as num).toInt()
                : null;
            return Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 14),
              child: Column(
                children: [
                  // حلقة متدرجة خفيفة حول الصورة
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Colors.white, Color(0xFF444444)],
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black,
                      ),
                      child: MivoAvatarView(
                        name: name,
                        avatarKey: avatarKey,
                        avatarUpdatedAt: avatarUpdatedAt,
                        radius: 46,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (username.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '@$username',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _ProfileStats(key: ValueKey(targetUid), uid: targetUid),
                  if (targetUid != MivoFirebase.currentUid) ...[
                    const SizedBox(height: 16),
                    MivoFollowButton(uid: targetUid, large: true),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// أرقام الحساب من ميفو فقط، بترتيب تيك توك: يتابع، متابِعون، إعجابات.
class _ProfileStats extends StatefulWidget {
  const _ProfileStats({super.key, required this.uid});

  final String uid;

  @override
  State<_ProfileStats> createState() => _ProfileStatsState();
}

class _ProfileStatsState extends State<_ProfileStats> {
  StreamSubscription<DatabaseEvent>? _videosSub;
  // لكل فيديو اشتراك إعجاباته
  final Map<String, StreamSubscription<DatabaseEvent>> _subs = {};
  final Map<String, int> _likes = {};
  StreamSubscription<DatabaseEvent>? _followingSub;
  StreamSubscription<DatabaseEvent>? _followersSub;
  int _following = 0;
  int _followers = 0;
  late final Stream<MivoPrivacy> _privacy = MivoPrivacy.watch(widget.uid);

  @override
  void initState() {
    super.initState();
    final db = MivoFirebase.db!;
    _followingSub =
        db.ref('mivo_following/${widget.uid}').onValue.listen((e) {
      final n = MivoFollows.keysOf(e.snapshot.value).length;
      if (mounted) setState(() => _following = n);
    }, onError: (_) {});
    _followersSub =
        db.ref('mivo_followers/${widget.uid}').onValue.listen((e) {
      final n = MivoFollows.keysOf(e.snapshot.value).length;
      if (mounted) setState(() => _followers = n);
    }, onError: (_) {});
    _videosSub =
        db.ref('mivo_user_videos/${widget.uid}').onValue.listen((e) {
      final raw = e.snapshot.value;
      final ids = raw is Map ? raw.keys.map((k) => '$k').toSet() : <String>{};
      for (final id in _subs.keys.toList()) {
        if (ids.contains(id)) continue;
        _subs.remove(id)!.cancel();
        _likes.remove(id);
      }
      for (final id in ids) {
        if (_subs.containsKey(id)) continue;
        _subs[id] = db.ref('mivo_likes/$id').onValue.listen((e) {
          final v = e.snapshot.value;
          if (mounted) setState(() => _likes[id] = v is Map ? v.length : 0);
        }, onError: (_) {});
      }
      if (mounted) setState(() {});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _videosSub?.cancel();
    _followingSub?.cancel();
    _followersSub?.cancel();
    for (final s in _subs.values) {
      s.cancel();
    }
    super.dispose();
  }

  static int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

  Widget _stat(int value, String label, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
      width: 92,
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) {
              final n = v.round();
              return Text(
                n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              );
            },
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ],
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.uid == MivoFollows.me;
    return StreamBuilder<MivoPrivacy>(
      stream: _privacy,
      builder: (_, snap) {
        // غير المالك لا يضغط قبل معرفة الخصوصية، ولا على القائمة المخفية
        final p = snap.data ?? (snap.hasError ? const MivoPrivacy() : null);
        final canFollowing = mine || (p != null && !p.hideFollowing);
        final canFollowers = mine || (p != null && !p.hideFollowers);

        void hiddenNotice(String what) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('قائمة $what مخفية من قبل صاحب الحساب'),
            ));
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          textDirection: TextDirection.rtl,
          children: [
            _stat(_following, 'يتابع', onTap: () {
              if (p == null) return;
              if (!canFollowing) return hiddenNotice('«يتابع»');
              openMivoFollowLists(context, widget.uid);
            }),
            _stat(_followers, 'متابِعون', onTap: () {
              if (p == null) return;
              if (!canFollowers) return hiddenNotice('المتابِعين');
              openMivoFollowLists(context, widget.uid, initialTab: 1);
            }),
            _stat(_sum(_likes), 'إعجاب'),
          ],
        );
      },
    );
  }
}
