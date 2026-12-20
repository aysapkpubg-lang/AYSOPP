import 'dart:async';

import 'package:firebase_database/firebase_database.dart';

import 'app_database.dart';

/// لقطة بنفس واجهة DataSnapshot حتى لا تتغير الشاشات
class _SavedSnapshot implements DataSnapshot {
  _SavedSnapshot(this.ref, this.value);

  @override
  final DatabaseReference ref;
  @override
  final Object? value;

  @override
  String? get key => ref.key;
  @override
  Object? get priority => null;
  @override
  bool get exists => value != null;
  @override
  bool hasChild(String path) => child(path).exists;

  @override
  DataSnapshot child(String path) {
    Object? v = value;
    for (final part in path.split('/')) {
      v = v is Map ? v[part] : null;
    }
    return _SavedSnapshot(ref.child(path), v);
  }

  @override
  Iterable<DataSnapshot> get children {
    final v = value;
    if (v is! Map) return const [];
    return v.keys.map((k) => child('$k'));
  }
}

class _SavedEvent implements DatabaseEvent {
  _SavedEvent(this.snapshot);

  @override
  final DataSnapshot snapshot;
  @override
  DatabaseEventType get type => DatabaseEventType.value;
  @override
  String? get previousChildKey => null;
}

/// حفظ دائم لقوائم وبيانات نظام الدردشة.
/// تظهر النسخة المحفوظة على الجهاز أولاً، ثم تحل محلها البيانات الحية وتُحفظ.
class LocalStore {
  LocalStore._();

  static final Map<String, Object?> _memory = {};

  // لحظية (كتابة، اتصال، مسودة) أو أمنية (حظر) لا تُعرض من نسخة قديمة،
  // والرسائل لها جدولها الخاص
  static final RegExp _liveOnly = RegExp(
      r'^(\.info|presence|last_seen|user_status|group_presence|group_typing|'
      r'group_banned|bans|blocks|chat_blocks|group_messages|drafts)(/|$)'
      r'|/typing(/|$)|^chats/[^/]+/messages');

  /// آخر قيمة معروفة في هذه الجلسة (للعرض الفوري بلا وميض)
  static Object? peek(String path) => _memory[path];

  static Stream<Object?> watch(String path) =>
      events(FirebaseDatabase.instance.ref(path))
          .map((e) => e.snapshot.value);

  static Stream<DatabaseEvent> events(Query query) {
    final path = query.path;
    if (_liveOnly.hasMatch(path)) return query.onValue;
    return Stream<DatabaseEvent>.multi((controller) {
      var live = false;
      final sub = query.onValue.listen((e) {
        live = true;
        final v = e.snapshot.value;
        _memory[path] = v;
        controller.add(e);
        AppDatabase.instance.saveSnapshot(path, v).catchError((_) {});
      }, onError: (Object error, StackTrace stack) {
        // رفض القراءة (خصوصية أو إزالة من الجروب): نمسح النسخة المحفوظة
        _memory.remove(path);
        AppDatabase.instance.saveSnapshot(path, null).catchError((_) {});
        controller.addError(error, stack);
      });
      controller.onCancel = sub.cancel;
      AppDatabase.instance.snapshot(path).then((v) {
        if (!live && v != null && !controller.isClosed) {
          _memory[path] = v;
          controller.add(_SavedEvent(_SavedSnapshot(query.ref, v)));
        }
      }).catchError((_) {});
    }, isBroadcast: true);
  }
}

/// بديل onValue: يعرض المحفوظ على الجهاز ثم الحي
extension SavedQuery on Query {
  Stream<DatabaseEvent> get onSaved => LocalStore.events(this);
}
