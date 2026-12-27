import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'mivo_firebase.dart';

/// متابعة ميفو (قاعدة ميفو فقط، ولا علاقة لها بمتابعة الدردشات):
/// mivo_followers/<الشخص>/<المتابِع> = الوقت
/// mivo_following/<الشخص>/<المتابَع> = الوقت
class MivoFollows {
  MivoFollows._();

  /// من أتابعهم ومن يتابعونني. القيمة null تعني أن التحميل لم ينتهِ.
  static final ValueNotifier<Set<String>?> following = ValueNotifier(null);
  static final ValueNotifier<Set<String>?> followers = ValueNotifier(null);

  static bool _started = false;
  static StreamSubscription<DatabaseEvent>? _followingSub;
  static StreamSubscription<DatabaseEvent>? _followersSub;

  static String get me => MivoFirebase.currentUid ?? '';

  /// يبدأ الاستماع مرة واحدة، ويعيد الربط عند تبديل حساب ميفو.
  static Future<void> start() async {
    if (_started) return;
    _started = true;
    final FirebaseAuth auth = await MivoFirebase.auth;
    String? bound;
    auth.authStateChanges().listen((user) {
      final uid = user?.uid;
      if (uid == bound) return;
      bound = uid;
      _followingSub?.cancel();
      _followersSub?.cancel();
      following.value = null;
      followers.value = null;
      if (uid == null) return;
      final db = MivoFirebase.db!;
      _followingSub = db.ref('mivo_following/$uid').onValue.listen(
            (e) => following.value = keysOf(e.snapshot.value),
            onError: (_) => following.value = <String>{},
          );
      _followersSub = db.ref('mivo_followers/$uid').onValue.listen(
            (e) => followers.value = keysOf(e.snapshot.value),
            onError: (_) => followers.value = <String>{},
          );
    });
  }

  static Set<String> keysOf(Object? raw) =>
      raw is Map ? raw.keys.map((k) => '$k').toSet() : <String>{};

  static Future<void> follow(String uid) async {
    final db = await MivoFirebase.database;
    final my = me;
    if (my.isEmpty || uid.isEmpty || uid == my) return;
    await db.ref().update({
      'mivo_followers/$uid/$my': ServerValue.timestamp,
      'mivo_following/$my/$uid': ServerValue.timestamp,
    });
    // الإشعار منفصل وثانوي: فشله لا يلغي المتابعة. مفتاح ثابت فلا يتكرر.
    try {
      await db.ref('mivo_notifications/$uid/follow_$my').set({
        'type': 'follow',
        'fromUid': my,
        'videoId': '',
        'time': ServerValue.timestamp,
        'read': false,
      });
    } catch (_) {}
  }

  static Future<void> unfollow(String uid) async {
    final db = await MivoFirebase.database;
    final my = me;
    if (my.isEmpty || uid.isEmpty) return;
    await db.ref().update({
      'mivo_followers/$uid/$my': null,
      'mivo_following/$my/$uid': null,
    });
    try {
      await db.ref('mivo_notifications/$uid/follow_$my').remove();
    } catch (_) {
      // لا يوجد إشعار لحذفه
    }
  }

  /// إزالة شخص من متابعيّ (كما في تيك توك).
  static Future<void> removeFollower(String uid) async {
    final db = await MivoFirebase.database;
    final my = me;
    if (my.isEmpty || uid.isEmpty) return;
    await db.ref().update({
      'mivo_followers/$my/$uid': null,
      'mivo_following/$uid/$my': null,
    });
  }
}

const Color mivoFollowRed = Color(0xFFFE2C55);

/// زر المتابعة: متابعة / رد المتابعة (أحمر)، متابَع / أصدقاء (رمادي).
class MivoFollowButton extends StatefulWidget {
  const MivoFollowButton({super.key, required this.uid, this.large = false});

  final String uid;
  final bool large;

  @override
  State<MivoFollowButton> createState() => _MivoFollowButtonState();
}

class _MivoFollowButtonState extends State<MivoFollowButton> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    MivoFollows.start();
  }

  Future<void> _toggle(bool isFollowing) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (isFollowing) {
        await MivoFollows.unfollow(widget.uid);
      } else {
        await MivoFollows.follow(widget.uid);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تنفيذ المتابعة')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.large ? 168.0 : 104.0;
    final height = widget.large ? 42.0 : 32.0;
    return AnimatedBuilder(
      animation:
          Listenable.merge([MivoFollows.following, MivoFollows.followers]),
      builder: (context, _) {
        final mine = MivoFollows.following.value;
        if (mine == null) return SizedBox(width: width, height: height);
        if (widget.uid == MivoFollows.me) return const SizedBox.shrink();
        final isFollowing = mine.contains(widget.uid);
        final followsMe =
            MivoFollows.followers.value?.contains(widget.uid) ?? false;
        final label = isFollowing
            ? (followsMe ? 'أصدقاء' : 'متابَع')
            : (followsMe ? 'رد المتابعة' : 'متابعة');
        return SizedBox(
          width: width,
          height: height,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _busy ? null : () => _toggle(isFollowing),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      isFollowing ? const Color(0xFF2A2A2A) : mivoFollowRed,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: widget.large ? 15 : 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// دائرة (+) أسفل صورة الناشر في الفيديو: تتحول إلى ✓ ثم تختفي.
class MivoFollowBadge extends StatefulWidget {
  const MivoFollowBadge({super.key, required this.uid});

  final String uid;

  @override
  State<MivoFollowBadge> createState() => _MivoFollowBadgeState();
}

class _MivoFollowBadgeState extends State<MivoFollowBadge> {
  bool _done = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    MivoFollows.start();
  }

  @override
  void didUpdateWidget(covariant MivoFollowBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _done = false;
      _hidden = false;
    }
  }

  Future<void> _follow() async {
    if (_done) return;
    setState(() => _done = true);
    try {
      await MivoFollows.follow(widget.uid);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) setState(() => _hidden = true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _done = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تنفيذ المتابعة')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>?>(
      valueListenable: MivoFollows.following,
      builder: (context, mine, _) {
        final isFollowing = mine?.contains(widget.uid) ?? false;
        // عاد المستخدم فألغى المتابعة من مكان آخر: تظهر (+) من جديد
        if (!isFollowing && _hidden) {
          _hidden = false;
          _done = false;
        }
        final show = mine != null &&
            widget.uid != MivoFollows.me &&
            (!isFollowing || (_done && !_hidden));
        return AnimatedScale(
          scale: show ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: IgnorePointer(
            ignoring: !show,
            child: Semantics(
              button: true,
              label: 'متابعة',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _follow,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: _done ? Colors.white : mivoFollowRed,
                    shape: BoxShape.circle,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, a) =>
                        ScaleTransition(scale: a, child: child),
                    child: Icon(
                      _done ? Icons.check_rounded : Icons.add_rounded,
                      key: ValueKey(_done),
                      size: 16,
                      color: _done ? mivoFollowRed : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
