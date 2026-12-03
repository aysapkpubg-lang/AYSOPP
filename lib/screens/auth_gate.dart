import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'bans.dart';
import 'login_screen.dart';
import 'main_screen.dart';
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
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final Widget screen;
        if (snapshot.connectionState == ConnectionState.waiting) {
          screen = const WelcomeSplash(key: ValueKey('loading'));
        } else if (snapshot.hasData) {
          screen = const BanGuard(key: ValueKey('main'), child: MainScreen());
        } else {
          screen = const LoginScreen(key: ValueKey('login'));
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: screen,
        );
      },
    );
  }
}
