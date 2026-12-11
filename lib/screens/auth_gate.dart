import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'account_manager.dart';
import 'bans.dart';
import 'complete_profile_screen.dart';
import 'login_screen.dart';
import 'main_screen.dart';
import 'social_auth.dart';
import 'verify_email_screen.dart';
import 'welcome_splash.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    bannedNotice.addListener(_showBannedDialog);
  }

  @override
  void dispose() {
    bannedNotice.removeListener(_showBannedDialog);
    super.dispose();
  }

  // رسالة منبثقة تظهر بعد تسجيل الخروج التلقائي للمحظور
  void _showBannedDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            icon: const Icon(Icons.block, color: Colors.redAccent, size: 40),
            title: const Text('تم حظر حسابك'),
            content: const Text(
              'تم حظر حسابك من التطبيق، ولا يمكنك الاستمرار في استخدامه.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('حسناً'),
              ),
            ],
          ),
        ),
      );
    });
  }

  // نُبقي الاشتراك نفسه حتى لا تُعاد قراءة حالة الدخول عند كل إعادة بناء
  late final Stream<User?> _authStream =
      FirebaseAuth.instance.authStateChanges();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AccountManager.switching,
      builder: (context, switching, _) => StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        final Widget screen;
        if (switching) {
          // أثناء تبديل الحساب نعرض شاشة انتقال حتى تُغلق شاشات الحساب السابق
          screen = const AccountSwitchingScreen(key: ValueKey('switching'));
        } else if (snapshot.connectionState == ConnectionState.waiting) {
          screen = const WelcomeSplash(key: ValueKey('loading'));
        } else if (snapshot.hasData && isAccountVerified(snapshot.data!)) {
          // إكمال بيانات الحساب قبل فتح التطبيق، حتى لو أُغلق التطبيق أثناء التحقق
          screen = _CompleteRegistration(
            key: ValueKey('complete-${snapshot.data!.uid}'),
            user: snapshot.data!,
          );
        } else if (snapshot.hasData) {
          // الحساب موجود لكن البريد غير موثّق بعد
          screen = const VerifyEmailScreen(key: ValueKey('verify'));
        } else {
          screen = const LoginScreen(key: ValueKey('login'));
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: screen,
        );
      },
      ),
    );
  }
}

// نتيجة إكمال التسجيل
enum _Outcome { ready, taken, needsProfile }

// إكمال بيانات الحساب الموثّق (حجز الاسم والملف الشخصي) ثم فتح التطبيق
class _CompleteRegistration extends StatefulWidget {
  final User user;
  const _CompleteRegistration({super.key, required this.user});

  @override
  State<_CompleteRegistration> createState() => _CompleteRegistrationState();
}

class _CompleteRegistrationState extends State<_CompleteRegistration> {
  late Future<_Outcome> _future;
  bool _handledTaken = false;

  @override
  void initState() {
    super.initState();
    _future = _run();
  }

  // تحديث الرمز أولاً، لأن القواعد تعتمد على حالة التحقق فيه
  Future<_Outcome> _run() async {
    await widget.user.getIdToken(true);
    final ok = await completePendingRegistration(widget.user);
    if (!ok) return _Outcome.taken;

    // حسابات Google والهاتف لا تملك ملفاً بعد، فنطلب الاسم واسم المستخدم
    final profile = await FirebaseDatabase.instance
        .ref('users/${widget.user.uid}/username')
        .get();
    return profile.exists ? _Outcome.ready : _Outcome.needsProfile;
  }

  void _retry() => setState(() => _future = _run());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Outcome>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const WelcomeSplash();
        }
        if (snap.hasError) {
          return _RetryView(onRetry: _retry);
        }
        if (snap.data == _Outcome.needsProfile) {
          return CompleteProfileScreen(key: const ValueKey('profile'), onDone: _retry);
        }
        if (snap.data == _Outcome.taken) {
          // اسم المستخدم حُجز في الأثناء، فنحذف الحساب ليُنشأ من جديد
          if (!_handledTaken) {
            _handledTaken = true;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
                content: Text('اسم المستخدم مستخدم، أنشئ حساباً باسم آخر'),
                behavior: SnackBarBehavior.floating,
              ));
              await widget.user.delete();
            });
          }
          return const WelcomeSplash();
        }
        return const BanGuard(key: ValueKey('main'), child: MainScreen());
      },
    );
  }
}

class _RetryView extends StatelessWidget {
  final VoidCallback onRetry;
  const _RetryView({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF071C33),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'تعذر تجهيز حسابك الآن',
                style: TextStyle(
                    color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
              TextButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: const Text('تسجيل الخروج',
                    style: TextStyle(color: Colors.white54)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
