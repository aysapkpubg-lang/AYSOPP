import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class VerifyEmailNotice {
  VerifyEmailNotice(this.message);

  final String message;
}

class VerifyEmailState {
  const VerifyEmailState({
    this.checking = false,
    this.verified = false,
    this.cooldownLeft = 0,
    this.notice,
  });

  final bool checking;
  final bool verified;
  final int cooldownLeft;
  final VerifyEmailNotice? notice;

  VerifyEmailState copyWith({
    bool? checking,
    bool? verified,
    int? cooldownLeft,
    VerifyEmailNotice? notice,
  }) {
    return VerifyEmailState(
      checking: checking ?? this.checking,
      verified: verified ?? this.verified,
      cooldownLeft: cooldownLeft ?? this.cooldownLeft,
      notice: notice ?? this.notice,
    );
  }
}

/// منطق التحقق من البريد وإعادة إرسال الرابط.
class VerifyEmailCubit extends Cubit<VerifyEmailState> {
  VerifyEmailCubit() : super(const VerifyEmailState());

  Timer? _cooldown;

  Future<void> check() async {
    if (state.checking || state.verified) return;
    if (FirebaseAuth.instance.currentUser == null) return;
    _set(state.copyWith(checking: true));
    try {
      await FirebaseAuth.instance.currentUser!.reload();
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        _notify('لم يتم تأكيد البريد بعد. افتح الرابط المرسل إليك ثم حاول مجدداً');
      } else {
        _set(state.copyWith(verified: true));
      }
    } catch (e) {
      _notify('تعذر التحقق الآن: $e');
    } finally {
      _set(state.copyWith(checking: false));
    }
  }

  Future<void> resend() async {
    if (state.cooldownLeft > 0) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      _notify(e.code == 'too-many-requests'
          ? 'تم إرسال طلبات كثيرة، انتظر بضع دقائق ثم حاول مجدداً'
          : 'تعذر إرسال الرابط (${e.code})');
      return;
    } catch (_) {
      _notify('تعذر إرسال الرابط، تحقق من اتصال الإنترنت وحاول مجدداً');
      return;
    }
    if (isClosed) return;
    _notify('تم إرسال رابط التحقق إلى بريدك');
    _cooldown?.cancel();
    _set(state.copyWith(cooldownLeft: 60));
    _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
      _set(state.copyWith(cooldownLeft: state.cooldownLeft - 1));
      if (state.cooldownLeft <= 0) timer.cancel();
    });
  }

  Future<void> signOut() => FirebaseAuth.instance.signOut();

  void _notify(String message) =>
      _set(state.copyWith(notice: VerifyEmailNotice(message)));

  void _set(VerifyEmailState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() {
    _cooldown?.cancel();
    return super.close();
  }
}
