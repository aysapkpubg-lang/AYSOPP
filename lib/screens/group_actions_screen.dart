import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// تسجيل إجراء من إجراءات الإدارة في سجل الجروب (group_actions/<gid>).
/// يُكتب السجل مع المشرف الذي نفّذ الإجراء. السجل لا يُعدَّل ولا يُحذف.
Future<void> logGroupAction(
  String gid, {
  required String action,
  String? target,
  String? detail,
}) async {
  final me = FirebaseAuth.instance.currentUser?.uid;
  if (me == null) return;
  try {
    await FirebaseDatabase.instance.ref('group_actions/$gid').push().set({
      'action': action,
      'by': me,
      'target': target ?? '',
      if (detail != null && detail.isNotEmpty) 'detail': detail,
      'time': ServerValue.timestamp,
    });
  } catch (_) {
    // فشل التسجيل لا يوقف الإجراء نفسه
  }
}

const Map<String, String> _labels = {
  'kick': 'طرد عضو',
  'ban': 'منع عضو',
  'unban': 'رفع المنع',
  'mute': 'كتم عضو',
  'unmute': 'فك الكتم',
  'delete_message': 'حذف رسالة',
  'set_admin': 'ترقية لمشرف',
  'remove_admin': 'إزالة الإشراف',
};

const Map<String, IconData> _icons = {
  'kick': Icons.exit_to_app_rounded,
  'ban': Icons.block_rounded,
  'unban': Icons.lock_open_rounded,
  'mute': Icons.volume_off_rounded,
  'unmute': Icons.volume_up_rounded,
  'delete_message': Icons.delete_outline_rounded,
  'set_admin': Icons.shield_rounded,
  'remove_admin': Icons.shield_outlined,
};

class _Entry {
  final String action;
  final String by;
  final String target;
  final String? detail;
  final int time;
  const _Entry({
    required this.action,
    required this.by,
    required this.target,
    required this.detail,
    required this.time,
  });
}

class _Loaded {
  final List<_Entry> entries;
  final Map<String, String> names;
  const _Loaded(this.entries, this.names);
}

/// سجل إجراءات الإدارة: يراه مالك الجروب فقط، ويوضح المشرف المسؤول عن كل إجراء
class GroupActionsScreen extends StatefulWidget {
  const GroupActionsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupActionsScreen> createState() => _GroupActionsScreenState();
}

class _GroupActionsScreenState extends State<GroupActionsScreen> {
  late final Future<_Loaded> _future = _load();

  Future<_Loaded> _load() async {
    final db = FirebaseDatabase.instance;
    final snap = await db
        .ref('group_actions/${widget.groupId}')
        .orderByChild('time')
        .limitToLast(200)
        .get();

    final entries = <_Entry>[];
    final raw = snap.value;
    if (raw is Map) {
      for (final v in raw.values) {
        if (v is! Map) continue;
        entries.add(_Entry(
          action: '${v['action'] ?? ''}',
          by: '${v['by'] ?? ''}',
          target: '${v['target'] ?? ''}',
          detail: v['detail'] is String ? v['detail'] as String : null,
          time: v['time'] is int ? v['time'] as int : 0,
        ));
      }
    }
    entries.sort((a, b) => b.time.compareTo(a.time));

    // أسماء المشرفين والأعضاء المعنيين، مرة واحدة لكل uid
    final uids = <String>{
      for (final e in entries) ...[e.by, e.target],
    }..remove('');
    final names = <String, String>{};
    for (final uid in uids) {
      final v = (await db.ref('users/$uid/name').get()).value;
      names[uid] = v is String && v.trim().isNotEmpty ? v.trim() : 'مستخدم';
    }
    return _Loaded(entries, names);
  }

  String _formatTime(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سجل الإجراءات')),
      body: FutureBuilder<_Loaded>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(child: Text('تعذر تحميل السجل'));
          }
          final loaded = snap.data!;
          if (loaded.entries.isEmpty) {
            return const Center(child: Text('لا توجد إجراءات مسجلة بعد'));
          }
          String nameOf(String uid) => loaded.names[uid] ?? 'مستخدم';
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: loaded.entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final e = loaded.entries[i];
              final scheme = Theme.of(context).colorScheme;
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: scheme.primary.withValues(alpha: 0.14),
                    child: Icon(_icons[e.action] ?? Icons.history_rounded,
                        color: scheme.primary),
                  ),
                  title: Text(_labels[e.action] ?? e.action),
                  subtitle: Text(
                    [
                      'المشرف المسؤول: ${nameOf(e.by)}',
                      if (e.target.isNotEmpty) 'على: ${nameOf(e.target)}',
                      if (e.detail != null) e.detail!,
                      _formatTime(e.time),
                    ].join('\n'),
                    style: const TextStyle(height: 1.5),
                  ),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
