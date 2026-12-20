import '../auth/auth_state.dart';

class PhoneLoginState {
  const PhoneLoginState({
    this.verificationId,
    this.loading = false,
    this.signedIn = false,
    this.notice,
  });

  final String? verificationId;
  final bool loading;
  final bool signedIn;
  final AuthNotice? notice;

  bool get codeSent => verificationId != null;

  PhoneLoginState copyWith({
    String? verificationId,
    bool? loading,
    bool? signedIn,
    AuthNotice? notice,
  }) {
    return PhoneLoginState(
      verificationId: verificationId ?? this.verificationId,
      loading: loading ?? this.loading,
      signedIn: signedIn ?? this.signedIn,
      notice: notice ?? this.notice,
    );
  }
}
