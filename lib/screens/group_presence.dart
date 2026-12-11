import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// يتابع أعضاء الجروب وعدد المتصلين منهم لحظياً.
/// الاتصال يُقرأ من presence/<uid>/online، وهو يحترم خصوصية «إخفاء الحالة»
/// لأن المستخدم الذي أخفى حالته لا يُكتب online له إلا false.
class GroupPresenceCounter {
  GroupPresenceCounter(this.gid);

  final String gid;
  final ValueNotifier<int> total = ValueNotifier<int>(0);
  final ValueNotifier<int> online = ValueNotifier<int>(0);

  StreamSubscription<DatabaseEvent>? _membersSub;
  final Map<String, StreamSubscription<DatabaseEvent>> _subs = {};
  final Map<String, bool> _state = {};
  bool _started = false;
  bool _disposed = false;

  void start() {
    if (_started) return;
    _started = true;
    _membersSub = FirebaseDatabase.instance
        .ref('group_members/$gid')
        .onValue
        .listen((e) {
      if (_disposed) return;
      final v = e.snapshot.value;
      final uids = v is Map ? v.keys.map((k) => '$k').toSet() : <String>{};
      total.value = uids.length;

      // من خرج من الجروب نوقف متابعته
      for (final uid in _subs.keys.toList()) {
        if (!uids.contains(uid)) {
          _subs.remove(uid)?.cancel();
          _state.remove(uid);
        }
      }
      // من انضم نبدأ متابعته
      for (final uid in uids) {
        _subs.putIfAbsent(uid, () {
          return FirebaseDatabase.instance
              .ref('presence/$uid/online')
              .onValue
              .listen((ev) {
            if (_disposed) return;
            _state[uid] = ev.snapshot.value == true;
            _recount();
          }, onError: (_) {});
        });
      }
      _recount();
    }, onError: (_) {});
  }

  void _recount() {
    online.value = _state.values.where((on) => on).length;
  }

  void dispose() {
    _disposed = true;
    _membersSub?.cancel();
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
    total.dispose();
    online.dispose();
  }
}

/// نص «N عضو • M متصل» يتحدث تلقائياً
class GroupOnlineText extends StatefulWidget {
  const GroupOnlineText({super.key, required this.gid, this.style});

  final String gid;
  final TextStyle? style;

  @override
  State<GroupOnlineText> createState() => _GroupOnlineTextState();
}

class _GroupOnlineTextState extends State<GroupOnlineText> {
  late final GroupPresenceCounter _counter = GroupPresenceCounter(widget.gid)
    ..start();

  @override
  void dispose() {
    _counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: Listenable.merge([_counter.total, _counter.online]),
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_counter.total.value} عضو', style: widget.style),
            const SizedBox(width: 8),
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFF4CAF50),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '${_counter.online.value} متصل',
              style: (widget.style ?? const TextStyle())
                  .copyWith(color: scheme.primary),
            ),
          ],
        );
      },
    );
  }
}
