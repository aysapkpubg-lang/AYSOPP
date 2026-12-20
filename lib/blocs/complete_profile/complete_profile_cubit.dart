import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../screens/username.dart';
import '../auth/auth_state.dart';
import 'complete_profile_state.dart';

/// منطق إكمال الحساب وحجز اسم المستخدم، منفصل عن الواجهة.
class CompleteProfileCubit extends Cubit<CompleteProfileState> {
  CompleteProfileCubit() : super(const CompleteProfileState());

  Future<void> save({required String name, required String username}) async {
    if (state.loading) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    name = name.trim();
    if (name.isEmpty) {
      _notify('أدخل الاسم');
      return;
    }
    final usernameError = validateUsername(username);
    if (usernameError != null) {
      _notify(usernameError);
      return;
    }

    _set(state.copyWith(loading: true));
    try {
      // إذا كان الاسم مستخدماً نضيف 5 أرقام عشوائية ونحاول مجدداً
      final base = username.trim().toLowerCase();
      var candidate = base;
      var claimed = await claimUsername(user.uid, candidate);
      final random = Random();
      for (var i = 0; i < 5 && !claimed; i++) {
        final digits = List.generate(5, (_) => random.nextInt(10)).join();
        candidate = '$base$digits';
        claimed = await claimUsername(user.uid, candidate);
      }
      if (!claimed) {
        _notify('تعذر حجز اسم مستخدم، جرّب اسماً آخر');
        return;
      }
      _set(state.copyWith(claimedUsername: candidate));
      await FirebaseDatabase.instance.ref('users/${user.uid}').set({
        'name': name,
        'username': candidate,
      });
      _set(state.copyWith(done: true));
    } on FirebaseException catch (e) {
      _notify('خطأ في قاعدة البيانات: ${e.message ?? e.code}');
    } catch (e) {
      _notify('حدث خطأ غير متوقع: $e');
    } finally {
      _set(state.copyWith(loading: false));
    }
  }

  Future<void> signOut() => FirebaseAuth.instance.signOut();

  void _notify(String message) =>
      _set(state.copyWith(notice: AuthNotice(message)));

  void _set(CompleteProfileState next) {
    if (!isClosed) emit(next);
  }
}
