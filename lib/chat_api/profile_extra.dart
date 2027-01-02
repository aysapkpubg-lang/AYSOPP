import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// Bio and social links stored on the server (users.bio, users.social_links).
/// Returns null on failure so the UI can simply show nothing.
Future<Map<String, dynamic>?> fetchProfileExtra(String authUid) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/users/$authUid/extra'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// Saves the bio and/or social links for the signed-in user.
Future<bool> saveProfileExtra({String? bio, Map<String, String>? links}) async {
  try {
    final body = <String, dynamic>{};
    if (bio != null) body['bio'] = bio;
    if (links != null) body['social_links'] = links;
    final res = await http
        .patch(
          Uri.parse('$chatApiBase/api/me/extra'),
          headers: await pmAuthHeaders(),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Saves name, username and/or avatar on the server. Returns the HTTP status
/// (200 ok, 429 cooldown, 409 username taken, 400 invalid).
Future<int> saveProfileAccount({
  String? displayName,
  String? username,
  String? avatar,
}) async {
  try {
    final body = <String, dynamic>{};
    if (displayName != null) body['display_name'] = displayName;
    if (username != null) body['username'] = username;
    if (avatar != null) body['avatar'] = avatar;
    final res = await http
        .patch(
          Uri.parse('$chatApiBase/api/me/account'),
          headers: await pmAuthHeaders(),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode;
  } catch (_) {
    return 0;
  }
}
