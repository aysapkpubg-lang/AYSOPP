import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// رسائل الجروب من الخادم الخاص (بدل Firebase). عند الفشل تُعاد null أو false.

/// آخر 100 رسالة في الجروب (للأعضاء فقط)
Future<List<Map<String, dynamic>>?> fetchGroupMessagesOnServer(String gid) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/group/$gid/messages'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  } catch (_) {
    return null;
  }
}

/// إرسال رسالة. الرد 409 يعني أن الرسالة بهذا المعرّف موجودة مسبقاً فتُعدّ ناجحة (إعادة محاولة آمنة).
Future<bool> sendGroupMessageOnServer(
  String gid,
  String id,
  String text, {
  String? replyTo,
  bool sticker = false,
}) async {
  try {
    final res = await http
        .post(
          Uri.parse('$chatApiBase/api/group/$gid/messages'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'id': id,
            'text': text,
            if (replyTo != null) 'replyTo': replyTo,
            'sticker': sticker,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 201 || res.statusCode == 409;
  } catch (_) {
    return false;
  }
}

/// تعديل نص رسالة يرسلها المستخدم نفسه
Future<bool> editGroupMessageOnServer(String gid, String id, String text) async {
  try {
    final res = await http
        .patch(
          Uri.parse('$chatApiBase/api/group/$gid/messages/$id/text'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// حذف رسالة: صاحبها، أو المالك والمشرف
Future<bool> deleteGroupMessageOnServer(String gid, String id) async {
  try {
    final res = await http
        .delete(
          Uri.parse('$chatApiBase/api/group/$gid/messages/$id'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// الكتابة الجارية في الجروب: حدث لحظي لبقية الأعضاء، ولا يُخزَّن
Future<void> sendGroupTypingOnServer(String gid, bool typing) async {
  try {
    await http
        .post(
          Uri.parse('$chatApiBase/api/group/$gid/typing'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'typing': typing}),
        )
        .timeout(const Duration(seconds: 10));
  } catch (_) {}
}

/// تفاعلات الجروب: {معرّف الرسالة: {المستخدم: الإيموجي}}
Future<Map<String, Map<String, String>>?> fetchGroupReactionsOnServer(String gid) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/group/$gid/reactions'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final raw = jsonDecode(res.body) as Map<String, dynamic>;
    return {
      for (final e in raw.entries)
        e.key: {
          for (final u in (e.value as Map).entries) u.key: u.value.toString(),
        },
    };
  } catch (_) {
    return null;
  }
}

/// وضع تفاعل على رسالة (يغيّر الإيموجي إن وُجد تفاعل سابق)
Future<bool> setGroupReactionOnServer(String gid, String msgId, String emoji) async {
  try {
    final res = await http
        .put(
          Uri.parse('$chatApiBase/api/group/$gid/msg/$msgId/reaction'),
          headers: {
            ...await pmAuthHeaders(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'emoji': emoji}),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// إزالة تفاعلي من الرسالة
Future<bool> removeGroupReactionOnServer(String gid, String msgId) async {
  try {
    final res = await http
        .delete(
          Uri.parse('$chatApiBase/api/group/$gid/msg/$msgId/reaction'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// تثبيت الجروب: {معرّف الرسالة: {by, sender, mt, text, time}}
Future<Map<String, Map<String, dynamic>>?> fetchGroupPinsOnServer(String gid) async {
  try {
    final res = await http
        .get(
          Uri.parse('$chatApiBase/api/group/$gid/pins'),
          headers: await pmAuthHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final raw = jsonDecode(res.body) as Map<String, dynamic>;
    return {
      for (final e in raw.entries) e.key: Map<String, dynamic>.from(e.value as Map),
    };
  } catch (_) {
    return null;
  }
}

/// تثبيت رسالة أو إلغاء تثبيتها. يُرجع null عند النجاح، أو رسالة خطأ للعرض.
Future<String?> setGroupPinOnServer(String gid, String msgId, {required bool pin}) async {
  try {
    final headers = await pmAuthHeaders();
    final uri = Uri.parse('$chatApiBase/api/group/$gid/pins/$msgId');
    final res = pin
        ? await http.put(uri, headers: headers).timeout(const Duration(seconds: 15))
        : await http.delete(uri, headers: headers).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) return null;
    if (res.statusCode == 409) {
      return 'وصلت للحد الأقصى من الرسائل المثبتة. ألغِ تثبيت رسالة أولاً';
    }
    return 'تعذّر تحديث التثبيت';
  } catch (_) {
    return 'تعذّر تحديث التثبيت';
  }
}
