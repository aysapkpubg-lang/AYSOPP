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

/// يضيف عضواً للجروب على الخادم (قبول طلب الانضمام). يعيد true عند النجاح
Future<bool> addMemberOnServer(String gid, String uid) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/group/$gid/members/$uid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يزيل عضواً من الجروب على الخادم. يعيد true عند النجاح
Future<bool> removeMemberOnServer(String gid, String uid) async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/group/$gid/members/$uid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يغيّر دور عضو ('admin' أو 'member') على الخادم. يعيد true عند النجاح
Future<bool> setMemberRoleOnServer(String gid, String uid, String role) async {
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    final res = await http
        .patch(Uri.parse('$chatApiBase/api/group/$gid/members/$uid/role'),
            headers: headers, body: jsonEncode({'role': role}))
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يحظر عضواً من الجروب على الخادم، فلا يستطيع الكتابة ولا الانضمام. يعيد true عند النجاح
Future<bool> banMemberOnServer(String gid, String uid) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/group/$gid/ban/$uid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يرفع الحظر عن عضو على الخادم. يعيد true عند النجاح
Future<bool> unbanMemberOnServer(String gid, String uid) async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/group/$gid/ban/$uid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يحذف الجروب من الخادم مع رسائله وأعضائه (المالك فقط). يعيد true عند النجاح
Future<bool> deleteGroupOnServer(String gid) async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/group/$gid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 20));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يقدّم طلب انضمام لجروب خاص على الخادم. يعيد true عند النجاح
Future<bool> requestJoinOnServer(String gid) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/group/$gid/join-request'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يقبل طلب انضمام على الخادم، فيصبح العضو عضواً ويُحذف الطلب. يعيد true عند النجاح
Future<bool> approveJoinOnServer(String gid, String uid) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/group/$gid/join-requests/$uid/approve'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// يرفض طلب انضمام أو يلغيه على الخادم. يعيد true عند النجاح
Future<bool> deleteJoinOnServer(String gid, String uid) async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/group/$gid/join-requests/$uid'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}
