import 'package:flutter/material.dart';

import 'engraved_avatar_frame.dart';
import 'icy_avatar_frame.dart';
import 'nature_avatar_frame.dart';
import 'neon_orbit_avatar_frame.dart';
import 'pharaonic_avatar_frame.dart';
import 'platinum_avatar_frame.dart';

/// يربط معرّف الإطار المحفوظ في user_avatar_frame/{uid} بالإطار المرسوم.
/// نفس المعرّفات التي تسمح بها قواعد Firebase وتعرضها شاشة «إطارات الصورة».
///
/// نسبة الحشوة الداخلية لكل إطار (الجزء الذي يشغله الإطار من كل جهة)،
/// لنعرف حجم الصورة التي تتسع داخله. null = معرّف غير معروف (لا يُرسم إطار).
double? avatarFrameInset(String? id) {
  switch (id) {
    case 'platinum':
    case 'engraved':
    case 'pharaonic':
    case 'neon_orbit':
    case 'nature':
    case 'icy':
      return 0.16;
  }
  return null;
}

/// يلفّ [child] بالإطار المطلوب بحجم خارجي [size]، أو يعيد null إذا كان المعرّف غير معروف.
Widget? buildAvatarFrame(String? id, double size, Widget child) {
  switch (id) {
    case 'platinum':
      return PlatinumAvatarFrame(size: size, child: child);
    case 'engraved':
      return EngravedAvatarFrame(size: size, child: child);
    case 'pharaonic':
      return PharaonicAvatarFrame(size: size, child: child);
    case 'neon_orbit':
      return NeonOrbitAvatarFrame(size: size, child: child);
    case 'nature':
      return NatureAvatarFrame(size: size, child: child);
    case 'icy':
      return IcyAvatarFrame(size: size, child: child);
  }
  return null;
}
