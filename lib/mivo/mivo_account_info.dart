import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'mivo_avatar_view.dart';
import 'mivo_firebase.dart';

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
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// أرقام الحساب من ميفو فقط: عدد الفيديوهات ومجموع الإعجابات والمشاهدات.
class _ProfileStats extends StatefulWidget {
  const _ProfileStats({super.key, required this.uid});

  final String uid;

  @override
  State<_ProfileStats> createState() => _ProfileStatsState();
}

class _ProfileStatsState extends State<_ProfileStats> {
  StreamSubscription<DatabaseEvent>? _videosSub;
  // لكل فيديو: اشتراك إعجاباته واشتراك مشاهداته
  final Map<String, List<StreamSubscription<DatabaseEvent>>> _subs = {};
  final Map<String, int> _likes = {};
  final Map<String, int> _views = {};

  @override
  void initState() {
    super.initState();
    final db = MivoFirebase.db!;
    _videosSub =
        db.ref('mivo_user_videos/${widget.uid}').onValue.listen((e) {
      final raw = e.snapshot.value;
      final ids = raw is Map ? raw.keys.map((k) => '$k').toSet() : <String>{};
      for (final id in _subs.keys.toList()) {
        if (ids.contains(id)) continue;
        for (final s in _subs.remove(id)!) {
          s.cancel();
        }
        _likes.remove(id);
        _views.remove(id);
      }
      for (final id in ids) {
        if (_subs.containsKey(id)) continue;
        _subs[id] = [
          db.ref('mivo_likes/$id').onValue.listen((e) {
            final v = e.snapshot.value;
            if (mounted) setState(() => _likes[id] = v is Map ? v.length : 0);
          }, onError: (_) {}),
          db.ref('mivo_views/$id').onValue.listen((e) {
            final v = e.snapshot.value;
            if (mounted) setState(() => _views[id] = v is num ? v.toInt() : 0);
          }, onError: (_) {}),
        ];
      }
      if (mounted) setState(() {});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _videosSub?.cancel();
    for (final list in _subs.values) {
      for (final s in list) {
        s.cancel();
      }
    }
    super.dispose();
  }

  static int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

  Widget _stat(int value, String label) {
    return SizedBox(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      textDirection: TextDirection.rtl,
      children: [
        _stat(_subs.length, 'فيديو'),
        _stat(_sum(_likes), 'إعجاب'),
        _stat(_sum(_views), 'مشاهدة'),
      ],
    );
  }
}
