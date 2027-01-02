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

/// قائمة طلبات الانضمام من الخادم للمالك والمشرفين. تُعيد null عند الفشل
Future<List<Map<String, dynamic>>?> fetchJoinRequestsOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/join-requests'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return null;
  }
}

/// أعضاء الجروب وأدوارهم من الخادم، ويشمل المحظورين بدور banned. تُعيد null عند الفشل
Future<List<Map<String, dynamic>>?> fetchMembersOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/members'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return null;
  }
}

/// دور المستخدم الحالي: owner/admin/member/banned، أو null إن لم يكن عضواً، أو 'unknown' عند فشل الاتصال
Future<String?> fetchMyRoleOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/me'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return 'unknown';
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['role'] as String?;
  } catch (_) {
    return 'unknown';
  }
}

/// إعدادات الجروب من الخادم: isPrivate و slowModeSeconds. تُعيد null عند الفشل
Future<Map<String, dynamic>?> fetchGroupSettingsOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/settings'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// يعدّل إعداداً واحداً أو أكثر على الخادم. يعيد true عند النجاح
Future<bool> patchGroupSettingsOnServer(String gid, {bool? isPrivate, int? slowModeSeconds}) async {
  try {
    final body = <String, dynamic>{};
    if (isPrivate != null) body['isPrivate'] = isPrivate;
    if (slowModeSeconds != null) body['slowModeSeconds'] = slowModeSeconds;
    final headers = await pmAuthHeaders();
    final res = await http
        .patch(Uri.parse('$chatApiBase/api/group/$gid/settings'),
            headers: {...headers, 'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// هل لدى المستخدم طلب انضمام معلق لهذا الجروب؟ تُعيد null عند الفشل
Future<bool?> fetchMyJoinPendingOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/join-request/me'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['pending'] == true;
  } catch (_) {
    return null;
  }
}

/// المعلومات الأساسية للجروب من الخادم: الاسم والوصف والمالك والكود والخصوصية. تُعيد null عند الفشل
Future<Map<String, dynamic>?> fetchGroupInfoOnServer(String gid) async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/group/$gid/info'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// الجروبات العامة للاستكشاف من الخادم (id, name, description, category, ownerUid, memberCount)
Future<List<Map<String, dynamic>>?> fetchPublicGroupsOnServer() async {
  try {
    final res = await http
        .get(Uri.parse('$chatApiBase/api/groups/public'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as List;
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return null;
  }
}

/// يطلب من الخادم رقم الجروب (يولّده إن لم يكن موجوداً) للمالك والمشرفين فقط
Future<String?> ensureGroupCodeOnServer(String gid) async {
  try {
    final res = await http
        .post(Uri.parse('$chatApiBase/api/group/$gid/ensure-code'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final code = jsonDecode(res.body)['code'];
    return code is String && code.isNotEmpty ? code : null;
  } catch (_) {
    return null;
  }
}
