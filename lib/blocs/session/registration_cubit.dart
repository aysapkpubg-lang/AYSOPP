import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

import '../../chat_api/server_auth.dart';

enum RegistrationStatus { loading, ready, needsProfile, taken, error }

/// Completes account setup (username and profile) using the server.
/// The server is the source of truth for the profile.
class RegistrationCubit extends Cubit<RegistrationStatus> {
  RegistrationCubit(this.user) : super(RegistrationStatus.loading) {
    load();
  }

  final User user;

  Future<void> load() async {
    _set(RegistrationStatus.loading);
    try {
      final token = await user.getIdToken(true);
      final res = await http
          .get(
            Uri.parse('$chatApiBase/api/me'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        _set(RegistrationStatus.error);
        return;
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final hasProfile = body['username'] != null;
      _set(hasProfile
          ? RegistrationStatus.ready
          : RegistrationStatus.needsProfile);
    } catch (_) {
      _set(RegistrationStatus.error);
    }
  }

  void _set(RegistrationStatus status) {
    if (!isClosed) emit(status);
  }
}
