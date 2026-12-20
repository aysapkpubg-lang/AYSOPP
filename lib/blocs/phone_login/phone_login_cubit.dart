import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth/auth_state.dart';
import 'phone_login_state.dart';

/// منطق تسجيل الدخول برقم الهاتف، منفصل عن الواجهة.
class PhoneLoginCubit extends Cubit<PhoneLoginState> {
  PhoneLoginCubit() : super(const PhoneLoginState());

  // لتجاهل ردود طلب قديم بعد تغيير الرقم
  int _request = 0;

  Future<void> sendCode(String phone) async {
    if (state.loading) return;
    phone = phone.trim();
    if (!phone.startsWith('+') || phone.length < 8) {
      _notify('اكتب الرقم بصيغة دولية تبدأ بـ + ورمز الدولة');
      return;
    }
    final request = ++_request;
    bool stale() => isClosed || request != _request;
    _set(state.copyWith(loading: true));
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (credential) async {
          // بعض أجهزة أندرويد تستقبل الرمز تلقائياً وتكمل الدخول
          await _signIn(credential);
        },
        verificationFailed: (e) {
          if (stale()) return;
          _set(state.copyWith(loading: false, notice: _notice(e)));
        },
        codeSent: (verificationId, _) {
          if (stale()) return;
          _set(state.copyWith(
            verificationId: verificationId,
            loading: false,
            notice: AuthNotice('تم إرسال رمز التحقق إلى هاتفك'),
          ));
        },
        codeAutoRetrievalTimeout: (verificationId) {
          if (stale()) return;
          _set(state.copyWith(
              verificationId: verificationId, loading: false));
        },
      );
    } on FirebaseAuthException catch (e) {
      _set(state.copyWith(loading: false, notice: _notice(e)));
    } catch (e) {
      _set(state.copyWith(
          loading: false, notice: AuthNotice('حدث خطأ غير متوقع: $e')));
    }
  }

  Future<void> verifyCode(String code) async {
    final verificationId = state.verificationId;
    if (state.loading || verificationId == null) return;
    code = code.trim();
    if (code.length < 6) {
      _notify('أدخل رمز التحقق المكون من 6 أرقام');
      return;
    }
    _set(state.copyWith(loading: true));
    await _signIn(PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: code,
    ));
  }

  void changeNumber() {
    if (state.loading) return;
    _request++;
    _set(const PhoneLoginState());
  }

  // AuthGate يكمل الباقي تلقائياً عند تغيّر حالة الدخول
  Future<void> _signIn(AuthCredential credential) async {
    try {
      await FirebaseAuth.instance.signInWithCredential(credential);
      _set(state.copyWith(loading: false, signedIn: true));
    } on FirebaseAuthException catch (e) {
      _set(state.copyWith(loading: false, notice: _notice(e)));
    } catch (e) {
      _set(state.copyWith(
          loading: false, notice: AuthNotice('حدث خطأ غير متوقع: $e')));
    }
  }

  void _notify(String message) =>
      _set(state.copyWith(notice: AuthNotice(message)));

  void _set(PhoneLoginState next) {
    if (!isClosed) emit(next);
  }

  AuthNotice _notice(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return AuthNotice(
            'رقم الهاتف غير صالح، اكتبه بصيغة دولية مثل +966500000000');
      case 'too-many-requests':
        return AuthNotice('تم إرسال طلبات كثيرة، انتظر قليلاً ثم حاول مجدداً');
      case 'invalid-verification-code':
        return AuthNotice('رمز التحقق غير صحيح');
      case 'session-expired':
        return AuthNotice('انتهت صلاحية الرمز، اطلب رمزاً جديداً');
      default:
        return AuthNotice(e.message ?? 'حدث خطأ');
    }
  }
}
