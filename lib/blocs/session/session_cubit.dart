import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../screens/account_manager.dart';

class SessionState {
  const SessionState({this.waiting = true, this.user, this.switching = false});

  final bool waiting;
  final User? user;
  final bool switching;
}

/// يتابع حالة الدخول وتبديل الحسابات.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit()
      : super(SessionState(switching: AccountManager.switching.value)) {
    AccountManager.switching.addListener(_onSwitching);
    _subscription = FirebaseAuth.instance.authStateChanges().listen(
          (user) => emit(SessionState(
            waiting: false,
            user: user,
            switching: AccountManager.switching.value,
          )),
        );
  }

  late final StreamSubscription<User?> _subscription;

  void _onSwitching() => emit(SessionState(
        waiting: state.waiting,
        user: state.user,
        switching: AccountManager.switching.value,
      ));

  @override
  Future<void> close() {
    AccountManager.switching.removeListener(_onSwitching);
    _subscription.cancel();
    return super.close();
  }
}
