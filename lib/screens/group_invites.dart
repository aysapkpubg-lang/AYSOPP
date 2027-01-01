import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

import 'groups.dart';

/// خيارات «من يستطيع إضافتي للجروبات»، وتُحفظ في group_add_privacy/<uid>
const String kAddEveryone = 'everyone';
const String kAddFriends = 'friends';
const String kAddNobody = 'nobody';

String addPrivacyLabel(String? v) {
  switch (v) {
    case kAddFriends:
      return 'الأصدقاء فقط';
    case kAddNobody:
      return 'لا أحد';
    default:
      return 'الجميع';
  }
}

String _myUid() => currentUserId()!;

/// هل يسمح إعداد المستخدم بإضافته؟ (القواعد تتحقق من ذلك أيضاً على الخادم)
Future<String?> _privacyBlock(String me, String target) async {
  final db = FirebaseDatabase.instance;
  final v = (await db.ref('group_add_privacy/$target').get()).value;
  final privacy = v is String ? v : kAddEveryone;
  if (privacy == kAddNobody) return 'هذا المستخدم لا يقبل الإضافة للجروبات';
  if (privacy == kAddFriends) {
    // الصديق: كل طرف يتابع الآخر
    final a = (await db.ref('following/$me/$target').get()).exists;
    final b = (await db.ref('following/$target/$me').get()).exists;
    if (!(a && b)) return 'هذا المستخدم يقبل الإضافة من الأصدقاء فقط';
  }
  return null;
}

/// سبب منع الدعوة إن وُجد، أو null إن كانت مسموحة
Future<String?> inviteBlockReason(String target, String gid) async {
  final me = _myUid();
  if (target == me) return 'لا يمكنك دعوة نفسك';
  final db = FirebaseDatabase.instance;
  if ((await db.ref('group_members/$gid/$target').get()).exists) {
    return 'هذا المستخدم عضو في الجروب بالفعل';
  }
  if ((await db.ref('group_banned/$gid/$target').get()).exists) {
    return 'هذا المستخدم ممنوع من هذا الجروب';
  }
  return _privacyBlock(me, target);
}

/// يرسل دعوة إلى مستخدم لينضم إلى الجروب. المشرف والمالك فقط
Future<String?> sendGroupInvite(String target, String gid) async {
  final reason = await inviteBlockReason(target, gid);
  if (reason != null) return reason;
  try {
    await FirebaseDatabase.instance.ref('group_invites/$target/$gid').set({
      'by': _myUid(),
      'time': ServerValue.timestamp,
    });
    return null;
  } on FirebaseException catch (e) {
    return e.code == 'permission-denied'
        ? 'لا يمكن إرسال الدعوة لهذا المستخدم'
        : 'تعذر إرسال الدعوة: ${e.message ?? e.code}';
  }
}

/// نافذة الإضافة بالاسم: المشرف يكتب اسم المستخدم فتُرسل له الدعوة
Future<void> showInviteDialog(BuildContext context, String gid) async {
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('إضافة عضو'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
            prefixText: '@',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('إرسال الدعوة'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (name == null || name.trim().isEmpty || !context.mounted) return;

  void snack(String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  final username = name.trim().replaceFirst('@', '').toLowerCase();
  final uid = (await FirebaseDatabase.instance.ref('usernames/$username').get())
      .value;
  if (uid is! String || uid.isEmpty) {
    snack('لا يوجد مستخدم بهذا الاسم');
    return;
  }
  final err = await sendGroupInvite(uid, gid);
  snack(err ?? 'تم إرسال الدعوة');
}

/// خيار «من يستطيع إضافتي للجروبات» داخل إعدادات الخصوصية
class AddPrivacyTile extends StatelessWidget {
  const AddPrivacyTile({super.key});

  @override
  Widget build(BuildContext context) {
    final me = _myUid();
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance.ref('group_add_privacy/$me').onSaved,
      builder: (context, snap) {
        final v = snap.data?.snapshot.value;
        final current = v is String ? v : kAddEveryone;
        return ListTile(
          leading: const Icon(Icons.group_add_rounded),
          title: const Text('من يستطيع إضافتي للجروبات'),
          subtitle: Text(addPrivacyLabel(current)),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () async {
            final choice = await showDialog<String>(
              context: context,
              builder: (ctx) => Directionality(
                textDirection: TextDirection.rtl,
                child: SimpleDialog(
                  title: const Text('من يستطيع إضافتي؟'),
                  children: [
                    for (final o in [kAddEveryone, kAddFriends, kAddNobody])
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, o),
                        child: Row(
                          children: [
                            Icon(o == current
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off),
                            const SizedBox(width: 12),
                            Text(addPrivacyLabel(o)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
            if (choice == null) return;
            await FirebaseDatabase.instance
                .ref('group_add_privacy/$me')
                .set(choice);
          },
        );
      },
    );
  }
}

/// الدعوات الواردة إليّ: تظهر في أعلى صفحة الاستكشاف مع قبول أو رفض
class GroupInvitesSection extends StatefulWidget {
  const GroupInvitesSection({super.key});

  @override
  State<GroupInvitesSection> createState() => _GroupInvitesSectionState();
}

class _GroupInvitesSectionState extends State<GroupInvitesSection> {
  StreamSubscription<DatabaseEvent>? _sub;
  List<MapEntry<String, String>> _invites = []; // gid -> uid الداعي

  @override
  void initState() {
    super.initState();
    _sub = FirebaseDatabase.instance
        .ref('group_invites/${_myUid()}')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      final list = <MapEntry<String, String>>[];
      if (v is Map) {
        for (final en in v.entries) {
          final val = en.value;
          final by = val is Map ? '${val['by'] ?? ''}' : '';
          list.add(MapEntry('${en.key}', by));
        }
      }
      if (mounted) setState(() => _invites = list);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_invites.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          for (final inv in _invites)
            _InviteCard(gid: inv.key, byUid: inv.value),
        ],
      ),
    );
  }
}

class _InviteCard extends StatefulWidget {
  const _InviteCard({required this.gid, required this.byUid});

  final String gid;
  final String byUid;

  @override
  State<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<_InviteCard> {
  late final Future<List<String>> _names = _loadNames();
  bool _busy = false;

  Future<List<String>> _loadNames() async {
    final db = FirebaseDatabase.instance;
    final g = (await db.ref('groups/${widget.gid}/name').get()).value;
    final u = (await db.ref('users/${widget.byUid}/name').get()).value;
    return [
      g is String && g.trim().isNotEmpty ? g.trim() : 'جروب',
      u is String && u.trim().isNotEmpty ? u.trim() : 'مستخدم',
    ];
  }

  Future<void> _answer(bool accept) async {
    setState(() => _busy = true);
    try {
      if (accept) await joinGroup(widget.gid);
      await FirebaseDatabase.instance
          .ref('group_invites/${_myUid()}/${widget.gid}')
          .remove();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(accept ? 'انضممت إلى الجروب' : 'تم رفض الدعوة')));
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر تنفيذ الطلب: ${e.message ?? e.code}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<List<String>>(
      future: _names,
      builder: (context, snap) {
        final names = snap.data ?? const ['جروب', 'مستخدم'];
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('دعوة إلى ${names[0]}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('من: ${names[1]}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => _answer(false),
                      child: const Text('رفض'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _busy ? null : () => _answer(true),
                      child: const Text('قبول'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
