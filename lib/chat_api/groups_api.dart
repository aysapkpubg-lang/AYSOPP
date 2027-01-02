import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// Mirrors a group create/update to the server. Best effort.
Future<void> syncGroupToServer(
    String id, String name, String description, String ownerUid) async {
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/groups/sync'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({
            'id': id,
            'name': name,
            'description': description,
            'ownerUid': ownerUid,
          }),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

Future<void> joinGroupOnServer(String gid) async {
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/group/$gid/join'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

Future<void> leaveGroupOnServer(String gid) async {
  try {
    await http
        .delete(
          Uri.parse('$chatApiBase/api/group/$gid/membership'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

/// My group ids from the server, or null if the request failed.
Future<List<String>?> fetchMyServerGroupIds() async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/groups/mine'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final rows = (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
    return rows.map((r) => '${r['id']}').toList();
  } catch (_) {
    return null;
  }
}

/// Stores the group's join code on the server (kept once set). Best effort.
Future<void> setGroupCodeOnServer(String gid, String code) async {
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/group/$gid/code'),
          headers: await pmAuthHeaders(),
          body: jsonEncode({'code': code}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}

/// Group id for a join code from the server, or null if not found / failed.
Future<String?> fetchGroupIdByCode(String code) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/groups/by-code/$code'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return '${body['id']}';
  } catch (_) {
    return null;
  }
}
