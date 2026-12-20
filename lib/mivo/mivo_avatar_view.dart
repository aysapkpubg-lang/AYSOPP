import 'package:flutter/material.dart';

import 'mivo_profile_service.dart';

/// صورة حساب ميفو من Blomp. الملف خاص، فتُعرض برابط موقّع مؤقت.
/// إن لم توجد صورة يظهر الحرف الأول من الاسم.
class MivoAvatarView extends StatelessWidget {
  const MivoAvatarView({
    super.key,
    required this.name,
    this.avatarKey = '',
    this.avatarUpdatedAt,
    this.radius = 40,
  });

  final String name;
  final String avatarKey;
  final int? avatarUpdatedAt;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final letter = Text(
      name.isNotEmpty ? name[0] : '?',
      style: TextStyle(
        color: Colors.white,
        fontSize: radius * 0.75,
        fontWeight: FontWeight.w800,
      ),
    );

    if (avatarKey.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white12,
        child: letter,
      );
    }

    return FutureBuilder<String>(
      future:
          MivoProfileService.avatarUrlFor(avatarKey, avatarUpdatedAt ?? 0),
      builder: (context, snap) {
        final url = snap.data;
        return CircleAvatar(
          radius: radius,
          backgroundColor: Colors.white12,
          backgroundImage: url != null ? NetworkImage(url) : null,
          child: url == null ? letter : null,
        );
      },
    );
  }
}
