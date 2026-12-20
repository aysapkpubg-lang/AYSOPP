import '../auth/auth_state.dart';

class CompleteProfileState {
  const CompleteProfileState({
    this.loading = false,
    this.done = false,
    this.claimedUsername,
    this.notice,
  });

  final bool loading;
  final bool done;
  final String? claimedUsername;
  final AuthNotice? notice;

  CompleteProfileState copyWith({
    bool? loading,
    bool? done,
    String? claimedUsername,
    AuthNotice? notice,
  }) {
    return CompleteProfileState(
      loading: loading ?? this.loading,
      done: done ?? this.done,
      claimedUsername: claimedUsername ?? this.claimedUsername,
      notice: notice ?? this.notice,
    );
  }
}
