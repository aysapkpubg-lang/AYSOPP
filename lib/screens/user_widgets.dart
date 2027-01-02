import '../chat_api/presence_api.dart';
import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'avatar_service.dart';
import 'user_profile_screen.dart';
import 'profile_preview.dart';
import 'name_colors.dart';
import '../data/app_database.dart';
import '../data/local_store.dart';
import '../chat_api/badge_cache.dart';

/// بيانات مستخدم مبسّطة تُقرأ من users/uid
class UserInfo {
  final String uid;
  final String name;
  final String username;
  final bool verified;
  // توثيق مدفوع (ذهبي)، يُمنح من لوحة الإدارة ويُعرض بدل الأزرق
  final bool goldVerified;
  // معرّف لون الاسم المختار (null = لم يختر)، ويُحترم فقط إن منحه المشرف لصاحب الحساب
  final String? nameColor;
  // مظهر الفقاعة المختار (null = لم يختر)
  final String? bubbleStyle;
  // الصورة الشخصية المفكوكة ترميزها (null = لا توجد صورة)
  final ImageProvider? avatarImage;
  // مستوى الباقة الممنوحة من المشرف (0 = بدون باقة)
  final int tier;
  // إخفاء شارة الباقة بجانب الاسم (تظهر علامة التوثيق بدلاً منها)
  final bool badgeHidden;
  // معرّف بانر الحساب المختار (null = بدون بانر)
  final String? banner;

  const UserInfo({
    required this.uid,
    required this.name,
    required this.username,
    required this.verified,
    this.goldVerified = false,
    this.nameColor,
    this.bubbleStyle,
    this.avatarImage,
    this.tier = 0,
    this.badgeHidden = false,
    this.banner,
  });

  factory UserInfo.fromValue(String uid, Object? value,
      {String? bubbleStyle,
      Set<String> nameColorGrants = const {},
      ImageProvider? avatarImage,
      String? banner}) {
    final m = value is Map ? value : const {};
    final chosen = m['nameColor'] is String ? m['nameColor'] as String : null;
    final rawTier = m['tier'];
    return UserInfo(
      uid: uid,
      name: '${m['name'] ?? ''}'.trim(),
      username: '${m['username'] ?? ''}'.trim(),
      verified: cachedBadges(uid)?.isVerified ?? (m['isVerified'] == true),
      goldVerified: cachedBadges(uid)?.goldVerified ?? (m['goldVerified'] == true),
      tier: rawTier is num ? rawTier.toInt() : 0,
      badgeHidden: m['badgeHidden'] == true,
      banner: banner,
      // اللون لا يُطبَّق إلا إن كان ممنوحاً من المشرف
      nameColor: chosen != null && nameColorGrants.contains(chosen)
          ? chosen
          : null,
      bubbleStyle: bubbleStyle,
      avatarImage: avatarImage,
    );
  }

  String get shownName => name.isEmpty ? 'مستخدم بدون اسم' : name;
  // لون الاسم المطبّق (null = اللون العادي)
  Color? get nameTint => nameColorFor(nameColor);
  String get initial => name.isNotEmpty ? name[0] : '?';

  // المقارنة بالقيمة: لا إعادة بناء إذا وصلت نفس البيانات
  @override
  bool operator ==(Object other) =>
      other is UserInfo &&
      other.uid == uid &&
      other.name == name &&
      other.username == username &&
      other.verified == verified &&
      other.goldVerified == goldVerified &&
      other.nameColor == nameColor &&
      other.bubbleStyle == bubbleStyle &&
      other.tier == tier &&
      other.badgeHidden == badgeHidden &&
      other.banner == banner &&
      identical(other.avatarImage, avatarImage);

  @override
  int get hashCode => Object.hash(
        uid,
        name,
        username,
        verified,
        goldVerified,
        nameColor,
        bubbleStyle,
        avatarImage,
        tier,
        badgeHidden,
        banner,
      );
}

/// مدخل مشترك لمستخدم واحد: اتصال واحد فقط مهما تكرر ظهوره في القائمة
class _UserEntry {
  final String uid;
  final ValueNotifier<UserInfo?> notifier = ValueNotifier<UserInfo?>(null);
  StreamSubscription<DatabaseEvent>? _sub;
  StreamSubscription<Object?>? _styleSub;
  StreamSubscription<DatabaseEvent>? _avatarSub;
  StreamSubscription<Object?>? _colorGrantsSub;
  StreamSubscription<Object?>? _bannerSub;
  StreamSubscription<Object?>? _bannerGrantsSub;
  Set<String> _bannerGrants = const {};
  Timer? _idle;
  int _refs = 0;
  Object? _userValue;
  String? _style;
  String? _banner;
  Set<String> _colorGrants = const {};
  // الصورة مفكوكة الترميز مرة واحدة فقط عند تغيّرها، لتبقى نفس المرجع بين التحديثات
  ImageProvider? _avatarImage;

  _UserEntry(this.uid) {
    badgeVersion.addListener(_emit);
  }

  String? _avatarB64;
  // هل وصلت الصورة من الخادم (أو كاش Firebase) في هذه الجلسة؟
  bool _avatarSeen = false;
  bool _cacheTried = false;

  // تحميل آخر نسخة محفوظة لتظهر فوراً، وتُستبدل بالبيانات الحية عند وصولها
  Future<void> _loadCache() async {
    try {
      final c = await AppDatabase.instance.cachedUser(uid);
      if (c == null) return;
      _userValue ??= c.data;
      final av = c.avatar;
      if (av != null && !_avatarSeen) {
        _avatarB64 = av;
        _avatarImage = avatarProvider(av);
      }
      _emit();
    } catch (_) {
      // فشل قراءة الكاش لا يمنع العرض من الخادم
    }
  }

  // حفظ آخر بيانات حية للمستخدم والصورة على الجهاز
  void _persist() {
    final v = _userValue;
    if (v == null) return;
    AppDatabase.instance
        .saveUser(uid, v, _avatarB64, keepAvatar: !_avatarSeen)
        .catchError((_) {});
  }

  void _emit() {
    notifier.value = UserInfo.fromValue(
      uid,
      _userValue,
      bubbleStyle: _style,
      nameColorGrants: _colorGrants,
      avatarImage: _avatarImage,
      banner: _banner != null && _bannerGrants.contains(_banner) ? _banner : null,
    );
  }

  void acquire() {
    _refs++;
    if (_refs == 1) fetchBadges([uid]);
    _idle?.cancel();
    _idle = null;
    if (!_cacheTried) {
      _cacheTried = true;
      _loadCache();
    }
    _sub ??= FirebaseDatabase.instance.ref('users/$uid').onValue.listen((e) {
      _userValue = e.snapshot.value;
      _emit();
      _persist();
    }, onError: (_) {});
    // مظهر الفقاعة للمستخدم نفسه: قراءة مشتركة مع بقية بياناته
    _styleSub ??= LocalStore.watch('user_bubble_style/$uid').listen(
      (v) {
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
        _avatarSeen = true;
        _avatarB64 = v is String ? v : null;
        _avatarImage = avatarProvider(v is String ? v : null);
        _emit();
        _persist();
      },
      onError: (_) {},
    );
    // ألوان الأسماء الممنوحة من المشرف: لا يظهر اللون لأحد إلا إن كان ممنوحاً
    _colorGrantsSub ??= LocalStore.watch('user_name_colors/$uid').listen(
      (v) {
        final granted = <String>{};
        if (v is Map) {
          v.forEach((k, val) {
            if (val == true) granted.add(k.toString());
          });
        }
        _colorGrants = granted;
        _emit();
      },
      onError: (_) {},
    );
    // بانرات الحساب الممنوحة من المشرف: لا يظهر البانر لأحد إلا إن كان ممنوحاً
    _bannerGrantsSub ??= LocalStore.watch('user_banner_grants/$uid').listen(
      (v) {
        final granted = <String>{};
        if (v is Map) {
          v.forEach((k, val) {
            if (val == true) granted.add(k.toString());
          });
        }
        _bannerGrants = granted;
        _emit();
      },
      onError: (_) {},
    );
    // بانر الحساب: يتحدّث لحظياً عند تغييره
    _bannerSub ??= LocalStore.watch('user_banner/$uid').listen(
      (v) {
        _banner = v is String && v.isNotEmpty ? v : null;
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
      _colorGrantsSub?.cancel();
      _colorGrantsSub = null;
      _bannerSub?.cancel();
      _bannerSub = null;
      _bannerGrantsSub?.cancel();
      _bannerGrantsSub = null;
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
  StreamSubscription<dynamic>? _presenceSub;
  StreamSubscription<DatabaseEvent>? _lastSeenSub;
  Map<dynamic, dynamic> _presence = {};
  Object? _lastSeen;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  // الاتصال يُقرأ من presence، وآخر ظهور من last_seen لأن له قواعد خصوصية مستقلة
  void _subscribe() {
    _presenceSub?.cancel();
    _lastSeenSub?.cancel();
    _presence = {};
    _lastSeen = null;
    final db = FirebaseDatabase.instance;
    // الاتصال من الخادم: يُحدَّث كل 20 ثانية (متصل = نبضة خلال آخر 90 ثانية)
    _pollOnline();
    _presenceSub = Stream.periodic(const Duration(seconds: 20))
        .listen((_) => _pollOnline());
    _lastSeenSub = db.ref('last_seen/${widget.uid}').onValue.listen((e) {
      if (mounted) setState(() => _lastSeen = e.snapshot.value);
    }, onError: (_) {
      // الخصوصية تمنع القراءة: نُخفي آخر ظهور فقط ويبقى الاتصال كما هو
      if (mounted) setState(() => _lastSeen = null);
    });
  }

  Future<void> _pollOnline() async {
    final p = await fetchUserPresence(widget.uid);
    if (!mounted) return;
    setState(() => _presence = p == null ? {} : {'online': p['online'] == true});
  }

  @override
  void didUpdateWidget(PresenceLive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _subscribe();
  }

  @override
  void dispose() {
    _presenceSub?.cancel();
    _lastSeenSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = <dynamic, dynamic>{
      ..._presence,
      if (_lastSeen is int) 'lastSeen': _lastSeen,
    };
    return widget.builder(context, data.isEmpty ? null : data);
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
  final bool previewOnLongPress;

  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 20,
    this.openProfileOnTap = true,
    this.previewOnLongPress = true,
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

    final avatar = photo(radius);

    if (!openProfileOnTap && !previewOnLongPress) return avatar;
    // عند ترك الضغطة العادية فارغة تصل إلى عنصر القائمة كما كانت
    return GestureDetector(
      onTap: openProfileOnTap
          ? () => openUserProfile(context, user.uid)
          : null,
      onLongPress: previewOnLongPress
          ? () => showProfilePreview(context, user.uid)
          : null,
      child: avatar,
    );
  }
}
