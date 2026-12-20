import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

/// قائمة الأشخاص الذين يرون آخر ظهورك رغم أنك أخفيته عن الجميع
/// تُحفظ في last_seen_exceptions/<uid>/<other>، والقواعد تتحقق منها عند القراءة
class LastSeenExceptionsScreen extends StatefulWidget {
  const LastSeenExceptionsScreen({super.key});

  @override
  State<LastSeenExceptionsScreen> createState() =>
      _LastSeenExceptionsScreenState();
}

class _LastSeenExceptionsScreenState extends State<LastSeenExceptionsScreen> {
  final String _me = FirebaseAuth.instance.currentUser!.uid;
  final TextEditingController _nameC = TextEditingController();
  StreamSubscription<DatabaseEvent>? _sub;
  List<String> _uids = [];
  final Map<String, String> _names = {};
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseDatabase.instance
        .ref('last_seen_exceptions/$_me')
        .onSaved
        .listen((e) async {
      final v = e.snapshot.value;
      final uids = v is Map ? v.keys.map((k) => '$k').toList() : <String>[];
      uids.sort();
      // أسماء من لم نعرف أسماءهم بعد
      for (final uid in uids) {
        if (_names.containsKey(uid)) continue;
        final n = (await FirebaseDatabase.instance.ref('users/$uid/name').get())
            .value;
        _names[uid] = n is String && n.trim().isNotEmpty ? n.trim() : 'مستخدم';
      }
      if (mounted) {
        setState(() {
          _uids = uids;
          _loaded = true;
        });
      }
    }, onError: (_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _nameC.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _add() async {
    final username = _nameC.text.trim().replaceFirst('@', '').toLowerCase();
    if (username.isEmpty) {
      _snack('اكتب اسم المستخدم أولاً');
      return;
    }
    setState(() => _busy = true);
    try {
      final uid =
          (await FirebaseDatabase.instance.ref('usernames/$username').get())
              .value;
      if (uid is! String || uid.isEmpty) {
        _snack('لا يوجد مستخدم بهذا الاسم');
        return;
      }
      if (uid == _me) {
        _snack('لا يمكنك إضافة نفسك');
        return;
      }
      if (_uids.contains(uid)) {
        _snack('هذا المستخدم في القائمة بالفعل');
        return;
      }
      await FirebaseDatabase.instance
          .ref('last_seen_exceptions/$_me/$uid')
          .set(true);
      _nameC.clear();
      _snack('تمت الإضافة');
    } on FirebaseException catch (e) {
      _snack('تعذر الإضافة: ${e.message ?? e.code}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String uid) async {
    await FirebaseDatabase.instance
        .ref('last_seen_exceptions/$_me/$uid')
        .remove();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('استثناءات آخر ظهور')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    'الأشخاص في هذه القائمة يرون آخر ظهورك. تعمل القائمة عندما يكون «إخفاء آخر ظهور» مفعلاً.',
                    style: TextStyle(height: 1.5),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameC,
                        textDirection: TextDirection.ltr,
                        onSubmitted: (_) => _add(),
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم',
                          prefixText: '@',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'إضافة',
                      onPressed: _busy ? null : _add,
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_uids.isEmpty)
                  const Text('لا توجد استثناءات بعد',
                      style: TextStyle(color: Colors.white54))
                else
                  for (final uid in _uids)
                    Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        leading: const CircleAvatar(
                            child: Icon(Icons.person_rounded)),
                        title: Text(_names[uid] ?? 'مستخدم'),
                        trailing: IconButton(
                          tooltip: 'إزالة',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => _remove(uid),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}
