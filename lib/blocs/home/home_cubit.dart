import '../../chat_api/groups_api.dart';
import '../../chat_api/chat_drafts.dart';
import '../../chat_api/chat_prefs.dart';
import '../../chat_api/chat_list.dart';
import '../../chat_api/chat_stream.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/app_database.dart';
import '../../data/local_store.dart';
import '../../screens/contact_aliases.dart';
import '../../screens/drafts.dart';
import '../../screens/groups.dart';
import '../../screens/message_cleanup.dart';
import '../../screens/message_requests.dart';
import '../../screens/presence.dart';
import '../../screens/push.dart';
import '../../screens/social_actions.dart';
import '../../services/update_service.dart';
import 'home_state.dart';

/// بيانات الشاشة الرئيسية واشتراكاتها، منفصلة عن الواجهة.
class HomeCubit extends Cubit<HomeState> {
  HomeCubit() : super(const HomeState()) {
    _start();
  }

  final String myUid = FirebaseAuth.instance.currentUser!.uid;
  final List<StreamSubscription<dynamic>> _subs = [];

  void _start() {
    UpdateService.check().then((info) => _set(state.copyWith(update: info)));
    _subs.add(draftsRefFor(myUid).onValue.listen(
          (e) => _setFirebaseDrafts(draftsFrom(e.snapshot.value)),
          onError: (_) {},
        ));
    _subs.add(watchIncomingRequests().listen(
          (list) => _set(state.copyWith(
              requestFrom: list.map((r) => '${r['senderUid']}').toSet())),
          onError: (_) {},
        ));
    ContactAliases.load();
    Presence.start();
    Push.register();
    // حفظ قوائم الرئيسية محلياً لتظهر فوراً
    for (final p in [
      'user_groups/$myUid',
      'user_pins/$myUid',
      'user_chat_pins/$myUid',
      'pinned_groups',
    ]) {
      FirebaseDatabase.instance.ref(p).keepSynced(true);
    }
    _watch('pinned_groups',
        (v) => _set(state.copyWith(adminPinned: _ids(v))));
    _watch('user_pins/$myUid', (v) => _set(state.copyWith(myPins: _ids(v))));
    _startServerChats();
    _loadCachedChats();
    // حذف الرسائل المنتهية عند فتح التطبيق
    MessageCleanup.run();
    // إصلاح فهرس أرقام جروباتي القديمة حتى تظهر بالبحث
    healOwnedGroupCodes();
  }

  // تظهر النسخة المحلية حتى يصل رد قاعدة البيانات
  Future<void> _loadCachedChats() async {
    try {
      final cached = await AppDatabase.instance.homeChats(myUid);
      if (state.chats == null && cached.isNotEmpty) {
        _set(state.copyWith(chats: cached));
      }
    } catch (_) {
      // فشل التخزين المحلي لا يوقف الشاشة
    }
  }

  void selectTab(int tab) => _set(state.copyWith(tab: tab));

  void hideUpdate() => _set(state.copyWith(updateHidden: true));

  Future<void> setArchived(String chatId, bool archived) =>
      setChatPref(chatId, archived: archived);

  void _watch(String path, void Function(Object? value) onValue) {
    _subs.add(LocalStore.watch(path).listen(onValue, onError: (_) {}));
  }

  List<String> _ids(Object? v) =>
      v is Map ? (v.keys.map((k) => '$k').toList()..sort()) : <String>[];

  // الدردشات الخاصة (المفتاح = معرّف الدردشة)، الأحدث أولاً
  List<ChatEntry> _entries(Object? raw) {
    if (raw is! Map) return [];
    final entries = raw.entries
        .where((e) => e.value is Map && (e.value as Map)['with'] != null)
        .map((e) => MapEntry(
              '${e.key}',
              Map<String, dynamic>.from(e.value as Map),
            ))
        .toList();
    entries.sort((a, b) => ((b.value['updatedAt'] ?? 0) as int)
        .compareTo((a.value['updatedAt'] ?? 0) as int));
    return entries;
  }

  // قائمة المحادثات من الخادم: عند البدء، وعند وصول رسالة، وكل 20 ثانية احتياطاً
  void _startServerChats() {
    _refreshChats();
    _subs.add(chatPrefChanges.stream.listen(_applyPref));
    _subs.add(ChatStream.events.listen((_) => _refreshChats()));
    _subs.add(Stream.periodic(const Duration(seconds: 20))
        .listen((_) => _refreshChats()));
  }

  Future<void> _refreshChats() async {
    _refreshPrefs();
    _refreshMyGroups();
    _refreshServerDrafts();
    final rows = await fetchServerChats();
    if (rows == null || isClosed) return;
    final chats = rows
        .map((r) => MapEntry('${r['chatId']}', <String, dynamic>{
              'with': r['otherUid'],
              'updatedAt': r['lastTime'] ?? 0,
            }))
        .toList();
    _set(state.copyWith(chats: chats));
    AppDatabase.instance.saveHomeChats(myUid, chats).catchError((_) {});
  }

  // تطبيق تغيير أرشفة أو تثبيت فوراً على الشاشة
  void _applyPref(ChatPrefEvent e) {
    if (e.key == 'archived') {
      final s = Set<String>.from(state.archivedIds);
      if (e.value) {
        s.add(e.chatId);
      } else {
        s.remove(e.chatId);
      }
      _set(state.copyWith(archivedIds: s));
    } else if (e.key == 'pinned') {
      final l = List<String>.from(state.chatPins)..remove(e.chatId);
      if (e.value) l.add(e.chatId);
      l.sort();
      _set(state.copyWith(chatPins: l));
    }
  }

  // الأرشيف والتثبيت من الخادم
  Future<void> _refreshPrefs() async {
    final rows = await fetchChatPrefs();
    if (rows == null || isClosed) return;
    final archived = <String>{};
    final pinned = <String>[];
    for (final r in rows) {
      final id = '${r['chatId']}';
      if (r['archived'] == true) archived.add(id);
      if (r['pinned'] == true) pinned.add(id);
    }
    pinned.sort();
    _set(state.copyWith(archivedIds: archived, chatPins: pinned));
  }

  // المسودات: الجروبات من Firebase، والدردشات الخاصة من الخادم
  Map<String, String> _fbDrafts = {};
  Map<String, String> _srvDrafts = {};

  void _setFirebaseDrafts(Map<String, String> d) {
    _fbDrafts = d;
    _set(state.copyWith(drafts: {..._fbDrafts, ..._srvDrafts}));
  }

  Future<void> _refreshServerDrafts() async {
    final d = await fetchServerChatDrafts();
    if (d == null || isClosed) return;
    _srvDrafts = d;
    _set(state.copyWith(drafts: {..._fbDrafts, ..._srvDrafts}));
  }

  // قائمة مجموعاتي من الخادم
  Future<void> _refreshMyGroups() async {
    final ids = await fetchMyServerGroupIds();
    if (ids == null || isClosed) return;
    _set(state.copyWith(myGroups: ids));
  }

  void _set(HomeState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    for (final s in _subs) {
      s.cancel();
    }
    return super.close();
  }
}
