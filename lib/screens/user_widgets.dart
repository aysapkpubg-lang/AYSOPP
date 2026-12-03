import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'avatar_service.dart';
import 'avatar_frames.dart';
import 'user_profile_screen.dart';

/// بيانات مستخدم مبسّطة تُقرأ من users/uid
class UserInfo {
  final String uid;
  final String name;
  final String username;
  final bool verified;
  // رقم الباقة (0 = لا باقة) وهل أخفى المستخدم شارة البرونز
  final int tier;
  final bool badgeHidden;
  // مظهر الفقاعة المختار (null = لم يختر)
  final String? bubbleStyle;
  // إطار صورة الحساب المختار (null = لم يختر)
  final String? avatarFrame;
  // بانر الحساب المختار (null = لم يختر)
  final String? banner;
  // الصورة الشخصية المفكوكة ترميزها (null = لا توجد صورة)
  final ImageProvider? avatarImage;

  const UserInfo({
    required this.uid,
    required this.name,
    required this.username,
    required this.verified,
    this.tier = 0,
    this.badgeHidden = false,
    this.bubbleStyle,
    this.avatarFrame,
    this.banner,
    this.avatarImage,
  });

  factory UserInfo.fromValue(String uid, Object? value,
      {String? bubbleStyle,
      String? avatarFrame,
      String? banner,
      ImageProvider? avatarImage}) {
    final m = value is Map ? value : const {};
    final rawTier = m['tier'];
    return UserInfo(
      uid: uid,
      name: '${m['name'] ?? ''}'.trim(),
      username: '${m['username'] ?? ''}'.trim(),
      verified: m['isVerified'] == true,
      tier: rawTier is num ? rawTier.toInt() : 0,
      badgeHidden: m['badgeHidden'] == true,
      bubbleStyle: bubbleStyle,
      avatarFrame: avatarFrame,
      banner: banner,
      avatarImage: avatarImage,
    );
  }

  String get shownName => name.isEmpty ? 'مستخدم بدون اسم' : name;
  String get initial => name.isNotEmpty ? name[0] : '?';

  // المقارنة بالقيمة: لا إعادة بناء إذا وصلت نفس البيانات
  @override
  bool operator ==(Object other) =>
      other is UserInfo &&
      other.uid == uid &&
      other.name == name &&
      other.username == username &&
      other.verified == verified &&
      other.tier == tier &&
      other.badgeHidden == badgeHidden &&
      other.bubbleStyle == bubbleStyle &&
      other.avatarFrame == avatarFrame &&
      other.banner == banner &&
      identical(other.avatarImage, avatarImage);

  @override
  int get hashCode => Object.hash(
        uid,
        name,
        username,
        verified,
        tier,
        badgeHidden,
        bubbleStyle,
        avatarFrame,
        banner,
        avatarImage,
      );
}

/// مدخل مشترك لمستخدم واحد: اتصال واحد فقط مهما تكرر ظهوره في القائمة
class _UserEntry {
  final String uid;
  final ValueNotifier<UserInfo?> notifier = ValueNotifier<UserInfo?>(null);
  StreamSubscription<DatabaseEvent>? _sub;
  StreamSubscription<DatabaseEvent>? _styleSub;
  StreamSubscription<DatabaseEvent>? _avatarSub;
  StreamSubscription<DatabaseEvent>? _frameSub;
  StreamSubscription<DatabaseEvent>? _bannerSub;
  Timer? _idle;
  int _refs = 0;
  Object? _userValue;
  String? _style;
  String? _frame;
  String? _banner;
  // الصورة مفكوكة الترميز مرة واحدة فقط عند تغيّرها، لتبقى نفس المرجع بين التحديثات
  ImageProvider? _avatarImage;

  _UserEntry(this.uid);

  void _emit() {
    notifier.value = UserInfo.fromValue(
      uid,
      _userValue,
      bubbleStyle: _style,
      avatarFrame: _frame,
      banner: _banner,
      avatarImage: _avatarImage,
    );
  }

  void acquire() {
    _refs++;
    _idle?.cancel();
    _idle = null;
    _sub ??= FirebaseDatabase.instance.ref('users/$uid').onValue.listen((e) {
      _userValue = e.snapshot.value;
      _emit();
    }, onError: (_) {});
    // مظهر الفقاعة للمستخدم نفسه: قراءة مشتركة مع بقية بياناته
    _styleSub ??=
        FirebaseDatabase.instance.ref('user_bubble_style/$uid').onValue.listen(
      (e) {
        final v = e.snapshot.value;
        _style = v is String ? v : null;
        _emit();
      },
      onError: (_) {},
    );
    // الصورة الشخصية: تُحدَّث لحظياً عند تغييرها
    _avatarSub ??=
        FirebaseDatabase.instance.ref('avatars/$uid').onValue.listen(
      (e) {
        final v = e.snapshot.value;
        _avatarImage = avatarProvider(v is String ? v : null);
        _emit();
      },
      onError: (_) {},
    );
    // إطار صورة الحساب: يظهر لكل من يرى المستخدم ويتحدّث لحظياً
    _frameSub ??=
        FirebaseDatabase.instance.ref('user_avatar_frame/$uid').onValue.listen(
      (e) {
        final v = e.snapshot.value;
        _frame = v is String ? v : null;
        _emit();
      },
      onError: (_) {},
    );
    // بانر الحساب: يظهر أعلى الصفحة الشخصية ويتحدّث لحظياً
    _bannerSub ??=
        FirebaseDatabase.instance.ref('user_banner/$uid').onValue.listen(
      (e) {
        final v = e.snapshot.value;
        _banner = v is String ? v : null;
        _emit();
      },
      onError: (_) {},
    );
  }

  void release() {
    if (--_refs > 0) return;
    // نُبقي الاتصال لحظات حتى لا يُعاد فتحه عند التمرير السريع
    _idle = Timer(const Duration(seconds: 60), () {
      _sub?.cancel();
      _sub = null;
      _styleSub?.cancel();
      _styleSub = null;
      _avatarSub?.cancel();
      _avatarSub = null;
      _frameSub?.cancel();
      _frameSub = null;
      _bannerSub?.cancel();
      _bannerSub = null;
    });
  }
}

/// ذاكرة مشتركة لبيانات المستخدمين: تُعرض آخر قيمة فوراً بلا وميض
class UserCache {
  UserCache._();

  static final Map<String, _UserEntry> _entries = {};

  static _UserEntry _acquire(String uid) {
    final e = _entries.putIfAbsent(uid, () => _UserEntry(uid));
    e.acquire();
    return e;
  }
}

/// يبني واجهة من بيانات مستخدم محدّثة لحظياً
class UserLive extends StatefulWidget {
  final String uid;
  final Widget Function(BuildContext context, UserInfo user) builder;

  const UserLive({super.key, required this.uid, required this.builder});

  @override
  State<UserLive> createState() => _UserLiveState();
}

class _UserLiveState extends State<UserLive> {
  late _UserEntry _entry = UserCache._acquire(widget.uid);

  @override
  void didUpdateWidget(UserLive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _entry.release();
      _entry = UserCache._acquire(widget.uid);
    }
  }

  @override
  void dispose() {
    _entry.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserInfo?>(
      valueListenable: _entry.notifier,
      builder: (context, u, _) =>
          widget.builder(context, u ?? UserInfo.fromValue(widget.uid, null)),
    );
  }
}

/// يبني واجهة من حالة اتصال مستخدم محدّثة لحظياً
class PresenceLive extends StatefulWidget {
  final String uid;
  final Widget Function(BuildContext context, Map<dynamic, dynamic>? data)
      builder;

  const PresenceLive({super.key, required this.uid, required this.builder});

  @override
  State<PresenceLive> createState() => _PresenceLiveState();
}

class _PresenceLiveState extends State<PresenceLive> {
  late Stream<DatabaseEvent> _stream = _open();

  Stream<DatabaseEvent> _open() =>
      FirebaseDatabase.instance.ref('presence/${widget.uid}').onValue;

  @override
  void didUpdateWidget(PresenceLive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _stream = _open();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      key: ValueKey(widget.uid),
      stream: _stream,
      builder: (context, snap) {
        final v = snap.data?.snapshot.value;
        return widget.builder(context, v is Map ? v : null);
      },
    );
  }
}

/// اسم المستخدم بصيغة @username (يُعرض تحت الاسم)
class UsernameText extends StatelessWidget {
  final String username;
  final TextStyle? style;

  const UsernameText({super.key, required this.username, this.style});

  @override
  Widget build(BuildContext context) {
    if (username.isEmpty) return const SizedBox.shrink();
    return Text(
      '@$username',
      style: style ?? TextStyle(fontSize: 12, color: Colors.grey.shade600),
      textDirection: TextDirection.ltr,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// صورة رمزية بالحرف الأول، والضغط عليها يفتح الملف الشخصي
class UserAvatar extends StatelessWidget {
  final UserInfo user;
  final double radius;
  final bool openProfileOnTap;

  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 20,
    this.openProfileOnTap = true,
  });

  @override
  Widget build(BuildContext context) {
    // لون ثابت لكل مستخدم يُحسب من معرّفه، مع تدرج لوني للصورة الافتراضية
    final hue = (user.uid.hashCode % 360).abs().toDouble();
    final base = HSLColor.fromAHSL(1, hue, 0.55, 0.45).toColor();
    final light = HSLColor.fromAHSL(1, hue, 0.6, 0.6).toColor();

    Widget photo(double r) => user.avatarImage != null
        ? CircleAvatar(radius: r, backgroundImage: user.avatarImage)
        : Container(
            width: r * 2,
            height: r * 2,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [light, base],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Text(
              user.initial,
              style: TextStyle(
                fontSize: r * 0.9,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          );

    // الصورة تبقى بحجمها الكامل، والإطار يُرسم حولها من الخارج.
    // مساحة الصورة في التخطيط لا تتغير، فلا يختل ترتيب القوائم.
    final inset = avatarFrameInset(user.avatarFrame);
    Widget? framed;
    if (inset != null) {
      final outer = radius * 2 / (1 - inset * 2);
      final frame = buildAvatarFrame(user.avatarFrame, outer, photo(radius));
      if (frame != null) {
        framed = SizedBox(
          width: radius * 2,
          height: radius * 2,
          child: OverflowBox(
            minWidth: outer,
            maxWidth: outer,
            minHeight: outer,
            maxHeight: outer,
            child: frame,
          ),
        );
      }
    }
    final avatar = framed ?? photo(radius);

    if (!openProfileOnTap) return avatar;
    return GestureDetector(
      onTap: () => openUserProfile(context, user.uid),
      child: avatar,
    );
  }
}
