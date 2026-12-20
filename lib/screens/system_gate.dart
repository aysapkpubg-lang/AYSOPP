import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../mevo/mifo_screen.dart';
import '../mivo/mivo_firebase.dart';
import 'auth_gate.dart';
import 'last_system.dart';
import 'mivo_login_screen.dart';
import 'mivo_verify_email_screen.dart';
import 'share_intake.dart' show kAppNavigatorKey;
import 'system_picker_screen.dart';
import 'welcome_splash.dart';

/// يغلق الشاشات المفتوحة ثم ينتقل إلى النظام المطلوب (null = شاشة الاختيار).
Future<void> switchSystem(String? system) {
  kAppNavigatorKey.currentState?.popUntil((r) => r.isFirst);
  return LastSystem.open(system);
}

/// البوابة الأولى للتطبيق: تفتح آخر نظام سُجّل الدخول فيه، أو شاشة الاختيار.
class SystemGate extends StatefulWidget {
  const SystemGate({super.key});

  @override
  State<SystemGate> createState() => _SystemGateState();
}

class _SystemGateState extends State<SystemGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final saved = await LastSystem.read();
    var signedIn = false;
    try {
      if (saved == LastSystem.chats) {
        signedIn =
            await FirebaseAuth.instance.authStateChanges().first != null;
      } else if (saved == LastSystem.mevo) {
        final auth = await MivoFirebase.auth;
        signedIn = await auth.authStateChanges().first != null;
      }
    } catch (_) {
      // عند الفشل نعرض شاشة الاختيار
    }
    LastSystem.current.value = signedIn ? saved : null;
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const WelcomeSplash();
    return ValueListenableBuilder<String?>(
      valueListenable: LastSystem.current,
      builder: (context, system, _) {
        final Widget screen;
        if (system == LastSystem.chats) {
          screen = const AuthGate(key: ValueKey('chats'));
        } else if (system == LastSystem.mevo) {
          screen = const _MivoGate(key: ValueKey('mivo'));
        } else {
          screen = SystemPickerScreen(
            key: const ValueKey('picker'),
            onChatTap: () => LastSystem.open(LastSystem.chats),
            onMivoTap: () => LastSystem.open(LastSystem.mevo),
          );
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: screen,
        );
      },
    );
  }
}

/// ميفو: يفتح الحساب إن كان مسجَّلاً، وإلا شاشة دخول ميفو.
class _MivoGate extends StatefulWidget {
  const _MivoGate({super.key});

  @override
  State<_MivoGate> createState() => _MivoGateState();
}

class _MivoGateState extends State<_MivoGate> {
  bool? _loggedIn;
  bool _needsVerify = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  /// الدخول إلى ميفو يتطلب حساباً موثّق البريد. الحساب غير الموثّق يبقى مسجَّلاً
  /// لكن تظهر له شاشة التحقق بدل ميفو.
  Future<void> _check() async {
    var loggedIn = false;
    var needsVerify = false;
    try {
      final user = await MivoAuth.refreshCurrentUser();
      loggedIn = user != null && user.emailVerified;
      needsVerify = user != null && !user.emailVerified;
    } catch (_) {
      // تظهر شاشة دخول ميفو
    }
    if (mounted) {
      setState(() {
        _loggedIn = loggedIn;
        _needsVerify = needsVerify;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = _loggedIn;
    if (loggedIn == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    if (loggedIn) return const MifoScreen();
    if (_needsVerify) {
      return MivoVerifyEmailScreen(
        onVerified: _check,
        onBack: () async {
          await MivoAuth.signOut();
          await _check();
        },
      );
    }
    return MivoLoginScreen(
      onLoggedIn: _check,
      onBack: () => LastSystem.open(null),
    );
  }
}
