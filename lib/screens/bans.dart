import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import '../chat_api/current_user.dart';

/// أنواع الحظر التي تضعها لوحة التحكم. تُخزَّن في bans/{uid}/{النوع} = true
const String kBanDm = 'dm'; // حظر المراسلة الخاصة
const String kBanGroup = 'group'; // حظر الدردشة في الجروبات
const String kBanApp = 'app'; // حظر المستخدم من التطبيق

/// حالة حظر مستخدم
class UserBans {
  final bool dm;
  final bool group;
  final bool app;

  const UserBans({this.dm = false, this.group = false, this.app = false});

  factory UserBans.fromValue(Object? v) {
    if (v is Map) {
      return UserBans(
        dm: v[kBanDm] == true,
        group: v[kBanGroup] == true,
        app: v[kBanApp] == true,
      );
    }
    return const UserBans();
  }

  /// القيم كما هي (لوحة التحكم تمنع حظر حسابها نفسه)
  UserBans get effective => this;
}

/// يتابع حالة الحظر لمستخدم
Stream<UserBans> watchBans(String uid) {
  return FirebaseDatabase.instance
      .ref('bans/$uid')
      .onValue
      .map((e) => UserBans.fromValue(e.snapshot.value));
}

/// يزداد كلما طُرد مستخدم بسبب الحظر، فتظهر له رسالة «تم حظر حسابك»
final ValueNotifier<int> bannedNotice = ValueNotifier<int>(0);

/// يحيط بالتطبيق بعد تسجيل الدخول: إذا حُظر المستخدم من التطبيق
/// يُسجَّل خروجه تلقائياً وتظهر له الرسالة.
class BanGuard extends StatefulWidget {
  final Widget child;

  const BanGuard({super.key, required this.child});

  @override
  State<BanGuard> createState() => _BanGuardState();
}

class _BanGuardState extends State<BanGuard> {
  StreamSubscription<UserBans>? _sub;
  bool _kicked = false;

  @override
  void initState() {
    super.initState();
    final uid = currentUserId();
    if (uid == null) return;
    _sub = watchBans(uid).listen((b) {
      if (b.effective.app) _kick();
    }, onError: (_) {});
  }

  Future<void> _kick() async {
    if (_kicked) return;
    _kicked = true;
    bannedNotice.value++;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
