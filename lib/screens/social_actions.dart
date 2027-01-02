import '../chat_api/chat_prefs.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../chat_api/chat_list.dart' show fetchServerChats, deleteChatOnServer;
import '../chat_api/chat_list.dart' show fetchServerChats;
import 'package:flutter/material.dart';
import 'groups.dart' show GroupAvatar;
import 'chat_server_sync.dart';
import '../chat_api/blocks_api.dart';
import '../chat_api/group_messages_api.dart';

/// الحد الأقصى للتثبيت الشخصي (جروبات ودردشات معاً)
const int kMaxPersonalPins = 5;

String currentUid() => FirebaseAuth.instance.currentUser!.uid;

/// معرّف الدردشة الخاصة بين طرفين (نفس طريقة شاشة الدردشة)
String chatIdWith(String other) => ([currentUid(), other]..sort()).join('_');

/// عدد التثبيتات الحالية، مع تجاهل ما لا معنى له الآن (جروب غادرته أو دردشة حذفتها)
Future<int> countPersonalPins() async {
  final db = FirebaseDatabase.instance;
  final uid = currentUid();
  final groupPins = (await db.ref('user_pins/$uid').get()).value;
  final prefs = await fetchChatPrefs() ?? const <Map<String, dynamic>>[];
  final chatPins = {for (final r in prefs) if (r['pinned'] == true) '${r['chatId']}': true};
  final groups = (await db.ref('user_groups/$uid').get()).value;
  final chatList = await fetchServerChats() ?? const <Map<String, dynamic>>[];
  final chats = {for (final c in chatList) '${c['chatId']}': true};

  int valid(Object? pins, Object? existing) {
    if (pins is! Map || existing is! Map) return 0;
    return pins.keys.where((k) => existing.containsKey(k)).length;
  }

  return valid(groupPins, groups) + valid(chatPins, chats);
}

/// يثبّت أو يلغي تثبيت عنصر لي فقط. يعيد رسالة خطأ عند تجاوز الحد، أو null عند النجاح
Future<String?> setPersonalPin({
  required bool isChat,
  required String id,
  required bool pin,
}) async {
  if (isChat) {
    // التثبيت الشخصي للدردشات على الخادم فقط
    if (!pin) {
      _mirrorPin(id, false);
      return null;
    }
    if (await countPersonalPins() >= kMaxPersonalPins) {
      return 'وصلت للحد الأقصى ($kMaxPersonalPins) من التثبيتات. ألغِ تثبيت شيء لتثبيته';
    }
    _mirrorPin(id, true);
    return null;
  }
  final ref = FirebaseDatabase.instance.ref('user_pins/${currentUid()}/$id');
  if (!pin) {
    await ref.remove();
    return null;
  }
  final count = await countPersonalPins();
  if (count >= kMaxPersonalPins) {
    return 'وصلت للحد الأقصى ($kMaxPersonalPins) من التثبيتات. ألغِ تثبيت شيء لتثبيت غيره';
  }
  await ref.set(true);
  return null;
}

void _mirrorPin(String chatId, bool pinned) {
  emitChatPref(chatId, 'pinned', pinned);
  final other = otherUidOfChat(chatId);
  if (other != null) saveChatPref(other, pinned: pinned);
}

/// حظر مستخدم أو إلغاء حظره.
/// - blocks: قائمة حظري (لي فقط)
/// - hidden_from: يقرأها المحظور ليعرف أنه محظور فلا يرى حسابي
/// - chat_blocks: تمنع القواعد المحظور من إرسال رسائل خاصة لي
/// الجروبات المشتركة لا تتأثر.
Future<void> setBlocked(String other, bool blocked) {
  final me = currentUid();
  final chatId = chatIdWith(other);
  final firebaseWrite = FirebaseDatabase.instance.ref().update({
    'blocks/$me/$other': blocked ? true : null,
    'hidden_from/$other/$me': blocked ? true : null,
    'chat_blocks/$chatId/$me': blocked ? true : null,
  });
  // الخادم يمنع المراسلة، وFirebase يُبقي إخفاء الملف الشخصي
  return Future.wait([firebaseWrite, setServerBlock(other, blocked)])
      .then((_) {});
}

/// حذف الدردشة من جهتي: تُحذف رسائلي فيها من السيرفر، ورسائل الطرف الآخر تبقى.
Future<void> deleteMyChat(String other) async {
  final db = FirebaseDatabase.instance;
  final me = currentUid();
  final chatId = chatIdWith(other);
  // رسائلي تُحذف من الخادم، والدردشة تُخفى من قائمتي
  final ok = await deleteChatOnServer(other);
  if (!ok) throw Exception('تعذّر حذف الدردشة');
  await db.ref().update({
    'user_chats/$me/$chatId': null,
    'user_chat_pins/$me/$chatId': null,
  });
}

Future<void> confirmAndDeleteChat(BuildContext context, String other) async {
  final messenger = ScaffoldMessenger.of(context);
  if (await confirmDeleteChat(context)) {
    await deleteChatReportingError(messenger, other);
  }
}

/// نافذة تأكيد حذف المحادثة
Future<bool> confirmDeleteChat(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('حذف المحادثة'),
      content: const Text(
        'سيتم حذف رسائلك في هذه المحادثة من السيرفر نهائياً. رسائل الطرف الآخر لن تُحذف.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('حذف'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  return true;
}

/// يحذف المحادثة ويعرض رسالة إن تعذر الحذف
Future<void> deleteChatReportingError(
    ScaffoldMessengerState messenger, String other) async {
  try {
    await deleteMyChat(other);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('تعذر حذف المحادثة: $e')),
    );
  }
}

/// إعادة توجيه نص رسالة إلى دردشة خاصة أو جروب أنا عضو فيه
Future<void> forwardMessage(BuildContext context, String text,
    {String title = 'إعادة التوجيه إلى'}) async {
  final db = FirebaseDatabase.instance;
  final me = currentUid();
  final targets = <({String id, String name, bool isGroup})>[];

  try {
    for (final c in await fetchServerChats() ?? const <Map<String, dynamic>>[]) {
      final other = '${c['otherUid'] ?? ''}';
      if (other.isEmpty) continue;
      final name = (c['otherName'] ?? c['otherUsername'] ?? 'مستخدم').toString();
      targets.add((id: '${c['chatId']}', name: name, isGroup: false));
    }
    final groups = (await db.ref('user_groups/$me').get()).value;
    if (groups is Map) {
      for (final gid in groups.keys) {
        final g = (await db.ref('groups/$gid').get()).value;
        final name = g is Map ? '${g['name'] ?? 'جروب'}' : 'جروب';
        targets.add((id: '$gid', name: name, isGroup: true));
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر تحميل القائمة: $e')));
    }
    return;
  }

  if (!context.mounted) return;
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('لا توجد محادثات للتوجيه إليها')));
    return;
  }

  final chosen = await showDialog<({String id, String name, bool isGroup})>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        for (final t in targets)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, t),
            child: Row(children: [
              t.isGroup
                  ? GroupAvatar(gid: t.id, radius: 14)
                  : const Icon(Icons.person),
              const SizedBox(width: 12),
              Expanded(child: Text(t.name, overflow: TextOverflow.ellipsis)),
            ]),
          ),
      ],
    ),
  );
  if (chosen == null) return;

  try {
    if (chosen.isGroup) {
      // الجروب يُرسل إلى الخادم الخاص (بلا علامة «مُعاد توجيهها» حتى تُضاف للخادم)
      final ok = await sendGroupMessageOnServer(
        chosen.id,
        '${DateTime.now().microsecondsSinceEpoch}${me.substring(0, 6)}',
        text,
      );
      if (!ok) throw Exception('تعذر الإرسال إلى الجروب');
    } else {
      await db.ref('chats/${chosen.id}/messages').push().set({
        'sender': me,
        'text': text,
        'time': ServerValue.timestamp,
        'forwarded': true,
      });
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم التوجيه إلى ${chosen.name}')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر التوجيه: $e')));
    }
  }
}

/// كتم محادثة خاصة أو أرشفتها (إعداد شخصي لي فقط)
Future<void> setChatPref(String chatId, {bool? muted, bool? archived}) {
  final ref = FirebaseDatabase.instance.ref('user_chat_prefs/${currentUid()}/$chatId');
  final updates = <String, Object?>{
    if (muted != null) 'muted': muted,
    if (archived != null) 'archived': archived,
  };
  final otherPref = otherUidOfChat(chatId);
  if (archived != null) emitChatPref(chatId, 'archived', archived);
  if (otherPref != null) {
    saveChatPref(otherPref, archived: archived, muted: muted);
  }
  return ref.update(updates);
}

/// تعليم الدردشة كغير مقروءة (أو إزالة العلامة). تُزال تلقائياً عند فتحها
Future<void> setChatMarkedUnread(String chatId, bool marked) {
  return syncChatMarkToServer(chatId, currentUid(), marked);
}

/// قائمة الضغط المطوّل على جروب أو دردشة: تثبيت شخصي، وحذف للدردشات
Future<void> showPersonalPinSheet(
  BuildContext context, {
  required bool isChat,
  required String id,
  bool adminPinned = false,
  String? deleteChatWith,
}) async {
  final myPin = isChat
      ? ((await fetchChatPrefs()) ?? const <Map<String, dynamic>>[]).any((r) => r['chatId'] == id && r['pinned'] == true)
      : (await FirebaseDatabase.instance.ref('user_pins/${currentUid()}/$id').get()).value == true;
  if (!context.mounted) return;

  // حالة الكتم والأرشفة للدردشات الخاصة فقط
  bool muted = false;
  bool archived = false;
  bool markedUnread = false;
  if (deleteChatWith != null) {
    markedUnread = ((await fetchServerChats()) ?? const [])
        .any((c) => c['chatId'] == id && c['marked'] == true);
    final pref = (await FirebaseDatabase.instance
            .ref('user_chat_prefs/${currentUid()}/$id')
            .get())
        .value;
    if (pref is Map) {
      muted = pref['muted'] == true;
      archived = pref['archived'] == true;
    }
  }
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (adminPinned)
              const ListTile(
                leading: Icon(Icons.push_pin),
                title: Text('مثبّت من الإدارة لكل المستخدمين'),
                subtitle: Text('لا يمكن إلغاء تثبيته'),
              )
            else
              ListTile(
                leading: Icon(myPin ? Icons.push_pin_outlined : Icons.push_pin),
                title: Text(myPin ? 'إلغاء التثبيت عندي' : 'تثبيت عندي'),
                subtitle: Text(myPin
                    ? 'يظهر لك أنت فقط'
                    : 'الحد الأقصى $kMaxPersonalPins تثبيتات (جروبات ودردشات)'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final err = await setPersonalPin(
                      isChat: isChat, id: id, pin: !myPin);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              ),
            if (deleteChatWith != null)
              ListTile(
                leading: Icon(muted ? Icons.notifications_off : Icons.notifications_active),
                title: Text(muted ? 'تشغيل الإشعارات' : 'كتم الإشعارات'),
                onTap: () {
                  Navigator.pop(ctx);
                  setChatPref(id, muted: !muted);
                },
              ),
            if (deleteChatWith != null)
              ListTile(
                leading: Icon(archived ? Icons.unarchive_outlined : Icons.archive_outlined),
                title: Text(archived ? 'إلغاء الأرشفة' : 'أرشفة المحادثة'),
                onTap: () {
                  Navigator.pop(ctx);
                  setChatPref(id, archived: !archived);
                },
              ),
            if (deleteChatWith != null)
              ListTile(
                leading: Icon(markedUnread
                    ? Icons.mark_chat_read_outlined
                    : Icons.mark_chat_unread_outlined),
                title: Text(markedUnread
                    ? 'إزالة علامة غير مقروءة'
                    : 'تعليم كغير مقروءة'),
                subtitle: Text(markedUnread
                    ? 'تُزال العلامة وعدّادها'
                    : 'يظهر عداد 1 بجانب المحادثة حتى تفتحها'),
                onTap: () {
                  Navigator.pop(ctx);
                  setChatMarkedUnread(id, !markedUnread);
                },
              ),
            if (deleteChatWith != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('حذف المحادثة',
                    style: TextStyle(color: Colors.red)),
                subtitle: const Text('تُحذف رسائلي فيها من السيرفر'),
                onTap: () {
                  Navigator.pop(ctx);
                  confirmAndDeleteChat(context, deleteChatWith);
                },
              ),
          ],
        ),
      ),
    ),
  );
}
