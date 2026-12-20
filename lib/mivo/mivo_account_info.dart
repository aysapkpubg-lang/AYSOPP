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
          return const SizedBox(height: 60);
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
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  MivoAvatarView(
                    name: name,
                    avatarKey: avatarKey,
                    avatarUpdatedAt: avatarUpdatedAt,
                    radius: 40,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (username.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '@$username',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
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
