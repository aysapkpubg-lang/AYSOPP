import 'dart:convert';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

import '../../chat_api/server_auth.dart';
import '../../screens/username.dart';
import '../auth/auth_state.dart';
import 'complete_profile_state.dart';

/// Completes the account and claims a username on the server.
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
      final token = await user.getIdToken();
      if (token == null) {
        _notify('تعذر التحقق من الحساب، حاول مرة أخرى');
        return;
      }
      final base = username.trim().toLowerCase();
      var candidate = base;
      var result = await _post(token, name, candidate);
      final random = Random();
      // If the name is taken, add 5 random digits and retry
      for (var i = 0; i < 5 && result == 409; i++) {
        final digits = List.generate(5, (_) => random.nextInt(10)).join();
        candidate = '$base$digits';
        result = await _post(token, name, candidate);
      }
      if (result != 200) {
        _notify(result == 409
            ? 'تعذر حجز اسم مستخدم، جرّب اسماً آخر'
            : 'تعذر حفظ الملف الشخصي (${result})');
        return;
      }
      _set(state.copyWith(claimedUsername: candidate));
      _set(state.copyWith(done: true));
    } catch (e) {
      _notify('حدث خطأ غير متوقع: $e');
    } finally {
      _set(state.copyWith(loading: false));
    }
  }

  Future<int> _post(String token, String name, String username) async {
    final res = await http
        .post(
          Uri.parse('$chatApiBase/api/me/profile'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'display_name': name, 'username': username}),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode;
  }

  Future<void> signOut() => FirebaseAuth.instance.signOut();

  void _notify(String message) =>
      _set(state.copyWith(notice: AuthNotice(message)));

  void _set(CompleteProfileState next) {
    if (!isClosed) emit(next);
  }
}
