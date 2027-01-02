import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../chat_api/server_auth.dart';
import '../../screens/account_manager.dart';
import '../../screens/social_auth.dart';
import '../../screens/username.dart';
import '../../screens/verify_email_screen.dart';
import 'auth_state.dart';

/// منطق تسجيل الدخول وإنشاء الحساب، منفصل عن الواجهة.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit() : super(const AuthState());

  void switchMode(bool isLogin) {
    if (state.loading || state.isLogin == isLogin) return;
    emit(state.copyWith(isLogin: isLogin));
  }

  Future<void> submit({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    if (state.loading) return;
    email = email.trim();
    password = password.trim();
    if (email.isEmpty || password.isEmpty) {
      _notify('أدخل البريد الإلكتروني وكلمة المرور');
      return;
    }
    await _run(() async {
      if (state.isLogin) {
        await _login(email, password);
      } else {
        await _register(name.trim(), username, email, password);
      }
    }, 'حدث خطأ غير متوقع');
  }

  Future<void> googleSignIn() async {
    if (state.loading) return;
    await _run(() async {
      await signInWithGoogle();
    }, 'تعذر تسجيل الدخول بحساب Google');
  }

  Future<void> resetPassword(String email) async {
    email = email.trim();
    if (email.isEmpty) {
      _notify('أدخل بريدك الإلكتروني أولاً');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _notify('تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك');
    } on FirebaseAuthException catch (e) {
      _notify(_authMessage(e));
    } catch (e) {
      _notify('تعذر إرسال الرابط: $e');
    }
  }

  Future<void> _login(String email, String password) async {
    final cred = await FirebaseAuth.instance
        .signInWithEmailAndPassword(email: email, password: password);
    final user = cred.user;
    if (user != null) await AccountManager.rememberPassword(user, password);
    // نرسل توكن Firebase للسيرفر ليحفظ جلسته، كما يفعل زر Google
    if (user != null) await linkServerSession(await user.getIdToken());
  }

  Future<void> _register(
      String name, String username, String email, String password) async {
    if (name.isEmpty) {
      _notify('أدخل الاسم');
      return;
    }
    final usernameError = validateUsername(username);
    if (usernameError != null) {
      _notify(usernameError);
      return;
    }
    final cred = await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: password);
    final user = cred.user!;
    await AccountManager.rememberPassword(user, password);
    // لا تُكتب بيانات في قاعدة البيانات قبل التحقق من البريد
    await savePendingRegistration(
      uid: user.uid,
      name: name,
      username: username.trim(),
    );
    await user.sendEmailVerification();
  }

  Future<void> _run(Future<void> Function() action, String fallback) async {
    _set(state.copyWith(loading: true));
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      _notify(_authMessage(e));
    } on FirebaseException catch (e) {
      _notify('خطأ في قاعدة البيانات: ${e.message ?? e.code}');
    } catch (e) {
      _notify('$fallback: $e');
    } finally {
      _set(state.copyWith(loading: false));
    }
  }

  void _notify(String message) =>
      _set(state.copyWith(notice: AuthNotice(message)));

  // AuthGate قد يغلق الشاشة قبل انتهاء العملية
  void _set(AuthState next) {
    if (!isClosed) emit(next);
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'هذا البريد مسجّل مسبقاً';
      case 'invalid-email':
        return 'البريد الإلكتروني غير صالح';
      case 'weak-password':
        return 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'البريد أو كلمة المرور غير صحيحة';
      default:
        return e.message ?? 'حدث خطأ';
    }
  }
}
