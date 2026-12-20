import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../blocs/session/registration_cubit.dart';
import '../blocs/session/session_cubit.dart';
import 'account_manager.dart';
import 'bans.dart';
import 'complete_profile_screen.dart';
import 'login_screen.dart';
import 'main_screen.dart';
import 'social_auth.dart';
import 'system_gate.dart' show switchSystem;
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

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => SessionCubit(),
      child: BlocBuilder<SessionCubit, SessionState>(
        builder: (context, session) {
          final user = session.user;
          final Widget screen;
          if (session.switching) {
            // أثناء تبديل الحساب نعرض شاشة انتقال حتى تُغلق شاشات الحساب السابق
            screen = const AccountSwitchingScreen(key: ValueKey('switching'));
          } else if (session.waiting) {
            screen = const WelcomeSplash(key: ValueKey('loading'));
          } else if (user != null && isAccountVerified(user)) {
            screen = _CompleteRegistration(
              key: ValueKey('complete-${user.uid}'),
              user: user,
            );
          } else if (user != null) {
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

class _CompleteRegistration extends StatelessWidget {
  final User user;
  const _CompleteRegistration({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => RegistrationCubit(user),
      child: BlocConsumer<RegistrationCubit, RegistrationStatus>(
        listener: (context, status) {
          if (status != RegistrationStatus.taken) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('اسم المستخدم مستخدم، أنشئ حساباً باسم آخر'),
            behavior: SnackBarBehavior.floating,
          ));
        },
        builder: (context, status) {
          final cubit = context.read<RegistrationCubit>();
          switch (status) {
            case RegistrationStatus.loading:
            case RegistrationStatus.taken:
              return const WelcomeSplash();
            case RegistrationStatus.error:
              return _RetryView(onRetry: cubit.load);
            case RegistrationStatus.needsProfile:
              return CompleteProfileScreen(
                  key: const ValueKey('profile'), onDone: cubit.load);
            case RegistrationStatus.ready:
              return const _HomeChooser(key: ValueKey('home'));
          }
        },
      ),
    );
  }
}

/// حساب الدردشات جاهز: نفتح الدردشات دائماً.
class _HomeChooser extends StatelessWidget {
  const _HomeChooser({super.key});

  @override
  Widget build(BuildContext context) {
    return const BanGuard(key: ValueKey('main'), child: MainScreen());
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
                onPressed: () {
                  switchSystem(null);
                  FirebaseAuth.instance.signOut();
                },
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
