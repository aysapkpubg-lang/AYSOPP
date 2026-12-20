/// رسالة تُعرض مرة واحدة؛ كل نسخة جديدة تُظهر تنبيهاً جديداً.
class AuthNotice {
  AuthNotice(this.message);

  final String message;
}

class AuthState {
  const AuthState({this.isLogin = true, this.loading = false, this.notice});

  final bool isLogin;
  final bool loading;
  final AuthNotice? notice;

  AuthState copyWith({bool? isLogin, bool? loading, AuthNotice? notice}) {
    return AuthState(
      isLogin: isLogin ?? this.isLogin,
      loading: loading ?? this.loading,
      notice: notice ?? this.notice,
    );
  }
}
