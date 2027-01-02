import '../chat_api/chat_drafts.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'message_flash.dart';
import 'outbox_status.dart';
import 'group_server_sync.dart';
import 'streaks.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import '../chat_api/groups_api.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'package:flutter/services.dart';
import 'bans.dart';
import '../data/app_database.dart';

import 'group_info_screen.dart';
import 'groups.dart';
import 'reply_widgets.dart';
import 'recent_fade.dart';
import 'social_actions.dart';
import 'reports.dart';
import 'unread.dart';
import 'chat_sounds.dart';
import 'achievements.dart';
import 'reaction_sheet.dart';
import 'text_format.dart';
import 'group_welcome.dart';
import 'group_actions_screen.dart';
import 'group_stats_screen.dart';
import 'group_presence.dart';
import 'word_filter.dart';
import 'verified_bubble.dart';
import 'premium_send_effect.dart';
import 'message_cleanup.dart';
import '../chat_api/chat_stream.dart';
import '../chat_api/group_messages_api.dart';
import 'chat_background.dart';
import 'typing_indicator.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'media_message.dart';
import 'verified_badge.dart';
import 'stickers.dart';
import 'message_pins.dart';
import 'saved_messages.dart';
import 'drafts.dart';
import 'quick_replies.dart';
import 'translation.dart';
import 'group_polls.dart';

/// يفتح شاشة دردشة الجروب
void openGroup(BuildContext context, String gid) {
  Navigator.of(context).push(
    sharedAxisRoute(GroupChatScreen(groupId: gid)),
  );
}

/// نتيجة تحليل رسائل الجروب: القائمة مرتبة بالوقت + فهرس بالمعرّف
class _GroupMessages {
  final List<Map<String, dynamic>> list;
  final Map<String, Map<String, dynamic>> byId;

  const _GroupMessages(this.list, this.byId);
}

class GroupChatScreen extends StatefulWidget {
  final String groupId;

  const GroupChatScreen({super.key, required this.groupId});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _controller = TextEditingController();
  final String _myUid = FirebaseAuth.instance.currentUser!.uid;
  final _db = FirebaseDatabase.instance;


  // لا تُفتح الرسائل إلا للعضو. تُحلَّل مرة واحدة لكل حدث، لا عند كل إعادة بناء
  Stream<_GroupMessages>? _messagesStream;
  StreamSubscription<DatabaseEvent>? _memberSub;
  StreamSubscription<DatabaseEvent>? _bannedSub;
  bool? _member;
  bool? _banned;
  bool get _canRead =>
      !_deleted && _member == true && _banned == false;

  StreamSubscription<DatabaseEvent>? _ownerSub;
  String _ownerUid = '';
  bool _deleted = false;
  // دوري في الجروب: 'admin' للمالك والمشرفين
  String _myRole = 'member';
  // المالك والمشرف يستطيعان حذف رسائل الآخرين
  bool get _canManage => _ownerUid == _myUid || _myRole == 'admin';

  // الحذف التلقائي بعد 71 ساعة
  StreamSubscription<DatabaseEvent>? _offsetSub;
  Timer? _expiryTimer;
  Timer? _roleTimer;
  int _serverOffset = 0;
  int get _nowMs => DateTime.now().millisecondsSinceEpoch + _serverOffset;

  late final Stream<DatabaseEvent> _groupStream =
      // broadcast: الشريط يُبنى من جديد عند كل تحديد وإلغائه، فيُعاد الاشتراك في هذا الـ Stream
      _db.ref('groups/${widget.groupId}').onSaved.asBroadcastStream();
  DatabaseEvent? _lastGroupEvent;
  late final Stream<DatabaseEvent> _membersStream =
      _db.ref('group_members/${widget.groupId}').onSaved.asBroadcastStream();

  StreamSubscription<Map<String, dynamic>>? _typingSub;
  // من يكتب الآن: كل كاتب يُلغى بعد 5 ثوانٍ إن لم يصل ما يؤكد استمراره
  final Map<String, Timer> _typingTimers = {};
  List<String> _typingUids = [];
  Timer? _typingTimer;
  bool _disconnectSet = false;
  bool _joining = false;
  bool _isPrivate = false;
  // ترحيب المنضم حديثاً: رسالة عادية في أعلى المحادثة تُخفى بـ«فهمت»
  GroupInfo? _groupInfo;
  int? _joinedAt;
  bool _showWelcome = false;
  bool _welcomeChecked = false;
  Future<void> _maybeWelcome() async {
    final g = _groupInfo;
    final joined = _joinedAt;
    if (_welcomeChecked || g == null || joined == null) return;
    if (_member != true || _banned == true || !mounted) return;
    if (g.ownerUid == _myUid || !hasWelcomeContent(g)) return;
    if (!joinedRecently(joined)) return;
    _welcomeChecked = true;
    if (await isWelcomeDismissed(_myUid, widget.groupId, joined)) return;
    if (mounted) setState(() => _showWelcome = true);
  }

  Future<void> _dismissWelcome() async {
    final joined = _joinedAt;
    setState(() => _showWelcome = false);
    if (joined != null) {
      await dismissWelcome(_myUid, widget.groupId, joined);
    }
  }
  // الوضع البطيء: الفاصل بالثواني، وآخر وقت إرسال لي، والعد التنازلي
  int _slowSeconds = 0;
  int _lastSentMs = 0;
  final ValueNotifier<int> _cooldown = ValueNotifier<int>(0);
  Timer? _cooldownTimer;
  StreamSubscription? _slowSub;
  StreamSubscription? _lastSub;
  // الرد على رسالة
  Map<String, dynamic>? _replyTo;
  // الرسائل المثبتة في الجروب (الأحدث أولاً). التثبيت وإلغاؤه للمالك والمشرفين
  List<Map<String, dynamic>> _pins = [];
  bool _isPinned(String id) => _pins.any((p) => p['id'] == id);

  // ---------- الوضع البطيء ----------
  // المالك والمشرفون مستثنون من الفاصل (مثل القواعد في قاعدة البيانات)
  bool get _slowApplies => _slowSeconds > 0 && !_canManage;

  void startSlowMode() {
    _slowSub = _db.ref('group_slow/${widget.groupId}').onSaved.listen((e) {
      final v = e.snapshot.value;
      if (!mounted) return;
      setState(() => _slowSeconds = v is num ? v.toInt() : 0);
      _recomputeCooldown();
    }, onError: (_) {});
    _lastSub =
        _db.ref('group_last_msg/${widget.groupId}/$_myUid').onSaved.listen((e) {
      final v = e.snapshot.value;
      _lastSentMs = v is num ? v.toInt() : 0;
      _recomputeCooldown();
    }, onError: (_) {});
  }

  // يحسب الثواني المتبقية قبل أن أستطيع الإرسال، ويشغّل العدّاد إن لزم
  void _recomputeCooldown() {
    if (!mounted) return;
    int left = 0;
    if (_slowApplies && _lastSentMs > 0) {
      final ms = _lastSentMs + _slowSeconds * 1000 - _nowMs;
      left = ms > 0 ? (ms / 1000).ceil() : 0;
      if (left > _slowSeconds) left = _slowSeconds;
    }
    _cooldown.value = left;
    _cooldownTimer?.cancel();
    if (left <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = _cooldown.value - 1;
      if (next <= 0) {
        _cooldown.value = 0;
        t.cancel();
      } else {
        _cooldown.value = next;
      }
    });
  }

  // شارة الوضع البطيء فوق حقل الكتابة
  Widget _slowBanner() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _slowSeconds <= 0
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF132544),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x1FFFFFFF)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_bottom_rounded,
                        size: 16, color: Color(0xFF8FB8FF)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _canManage
                            ? 'الوضع البطيء: ${slowModeLabel(_slowSeconds)} بين الرسائل، وأنت مستثنى'
                            : 'الوضع البطيء: رسالة واحدة كل ${slowModeLabel(_slowSeconds)}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // زر الإرسال: يتحول إلى حلقة مؤقت أثناء الانتظار
  Widget _sendButton() {
    return ValueListenableBuilder<int>(
      valueListenable: _cooldown,
      builder: (context, left, _) {
        final waiting = left > 0 && _slowSeconds > 0;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutBack,
          child: waiting
              ? Tooltip(
                  key: const ValueKey('wait'),
                  message: 'الوضع البطيء: انتظر $left ثانية',
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: left / _slowSeconds),
                          duration: const Duration(milliseconds: 1000),
                          curve: Curves.linear,
                          builder: (context, v, _) => SizedBox(
                            width: 48,
                            height: 48,
                            child: CircularProgressIndicator(
                              value: v.clamp(0.0, 1.0),
                              strokeWidth: 3,
                              backgroundColor: const Color(0xFF132544),
                              valueColor: const AlwaysStoppedAnimation(
                                  Color(0xFF3D8BFF)),
                            ),
                          ),
                        ),
                        Text(
                          slowModeCountdownText(left),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Container(
                  key: const ValueKey('send'),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF3D8BFF), Color(0xFF6C4DFF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: IconButton(
                    tooltip: 'إرسال',
                    color: Colors.white,
                    padding: const EdgeInsets.all(13),
                    icon: const Icon(Icons.send_rounded),
                    onPressed: _send,
                  ),
                ),
        );
      },
    );
  }

  // الرسائل المحفوظة بنجمة (معرّفات فقط)
  Set<String> _savedIds = {};
  StreamSubscription<DatabaseEvent>? _savedSub;

  Future<void> _toggleSave(Map<String, dynamic> m) async {
    final id = m['id'] as String;
    // اسم الجروب يُجلب وقت الحفظ ليظهر مصدر الرسالة في المحفوظات
    String name = 'جروب';
    try {
      final v = (await _db.ref('groups/${widget.groupId}/name').get()).value;
      if (v is String && v.trim().isNotEmpty) name = v.trim();
    } catch (_) {}
    final err = await setSavedMessage(
      uid: _myUid,
      message: m,
      saved: !_savedIds.contains(id),
      isGroup: true,
      srcId: widget.groupId,
      srcName: name,
    );
    if (err != null) _showMessage(err);
  }

  Future<void> _togglePin(Map<String, dynamic> m) async {
    final err = await setGroupPinOnServer(
      widget.groupId,
      m['id'] as String,
      pin: !_isPinned(m['id'] as String),
    );
    if (err != null) _showMessage(err);
    await _refreshPins();
  }
  // حالة الكتابة تُبث عبر هذا المستمع فقط، لا عبر setState الذي يعيد بناء القائمة كلها
  final ValueNotifier<List<String>> _typingNotifier = ValueNotifier(const []);
  // حالة توثيقي (لفقاعات رسائلي؛ رسائل الآخرين تُقرأ من ملف كل مرسل)
  bool _meVerified = false;
  StreamSubscription<DatabaseEvent>? _meVerSub;
  // مظهر فقاعتي المختار (null = لم أختر)
  String? _meStyle;
  StreamSubscription<DatabaseEvent>? _meStyleSub;
  // حظر الأدمن لي من الدردشة في الجروبات (لا ينطبق على الأدمن)
  bool _chatBanned = false;
  StreamSubscription<UserBans>? _chatBanSub;

  // كتمي المؤقت في هذا الجروب: وقت انتهائه بالمللي ثانية (0 = غير مكتوم)
  int _muteUntil = 0;
  StreamSubscription<DatabaseEvent>? _muteSub;
  bool get _muted => _muteUntil > _nowMs;
  // التفاعلات بالإيموجي: معرّف الرسالة ← {معرّف المستخدم: الإيموجي}
  Map<String, Map<String, String>> _reactions = {};

  Future<void> _toggleReaction(String msgId, String emoji) async {
    if (_isArchived(_history[msgId])) return;
    try {
      // الضغط على نفس الإيموجي مرة أخرى يلغي التفاعل
      final ok = _reactions[msgId]?[_myUid] == emoji
          ? await removeGroupReactionOnServer(widget.groupId, msgId)
          : await setGroupReactionOnServer(widget.groupId, msgId, emoji);
      if (!ok) throw Exception('reaction failed');
      await _refreshReactions();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر حفظ التفاعل')));
      }
    }
  }

  // قائمة اختيار الإيموجي عند الضغطة الواحدة على الرسالة
  Future<void> _showReactPicker(Map<String, dynamic> m) async {
    if (_isArchived(m)) return;
    final id = m['id'] as String;
    final emoji =
        await showReactionSheet(context, selected: _reactions[id]?[_myUid]);
    if (emoji != null && mounted) await _toggleReaction(id, emoji);
  }

  // عرض التفاعلات أسفل الفقاعة مع عدد كل إيموجي
  Widget _reactionRow(String msgId) {
    final rs = _reactions[msgId];
    if (rs == null || rs.isEmpty) return const SizedBox.shrink();
    final counts = <String, int>{};
    for (final e in rs.values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
      child: Wrap(
        spacing: 4,
        children: counts.entries.map((c) {
          final mine = rs[_myUid] == c.key;
          return GestureDetector(
            onTap: () => _toggleReaction(msgId, c.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: mine ? const Color(0xFF2A6BFF) : const Color(0xFF263238),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('${c.key} ${c.value}',
                  style: const TextStyle(fontSize: 12, color: Colors.white)),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _chatBanSub = watchBans(_myUid).listen((b) {
      if (mounted) setState(() => _chatBanned = b.effective.group);
    }, onError: (_) {});
    _muteSub = _db
        .ref('group_mutes/${widget.groupId}/$_myUid')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _muteUntil = v is num ? v.toInt() : 0);
    }, onError: (_) {});
    _meVerSub = _db.ref('users/$_myUid').onSaved.listen((e) {
      if (mounted) setState(() => _meVerified = isAnyVerified(e.snapshot.value));
    }, onError: (_) {});
    _meStyleSub = _db.ref('user_bubble_style/$_myUid').onSaved.listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _meStyle = v is String ? v : null);
    }, onError: (_) {});
    _ownerSub = _db.ref('groups/${widget.groupId}').onSaved.listen((e) {
      _deleted = !e.snapshot.exists;
      final info = GroupInfo.fromValue(widget.groupId, e.snapshot.value);
      _ownerUid = info.ownerUid;
      _isPrivate = info.isPrivate;
      _groupInfo = info;
      _maybeWelcome();
      _updateAccess();
    }, onError: (_) {});
    // استعادة مسودة الجروب (مرة واحدة عند الفتح)
    _draftSub = _db.ref('drafts/$_myUid/${widget.groupId}').onSaved.listen((e) {
      if (_draftRestored) return;
      _draftRestored = true;
      final v = e.snapshot.value;
      if (v is Map && v['text'] is String && _controller.text.isEmpty) {
        _controller.text = v['text'] as String;
        _controller.selection =
            TextSelection.collapsed(offset: _controller.text.length);
      }
    }, onError: (_) {});
    _savedSub = savedRefFor(_myUid).onSaved.listen((e) {
      final v = e.snapshot.value;
      final ids = v is Map ? v.keys.map((k) => k.toString()).toSet() : <String>{};
      if (mounted) setState(() => _savedIds = ids);
    }, onError: (_) {});
    _refreshPins();
    _refreshReactions();
    startSlowMode();
    _offsetSub = _db.ref('.info/serverTimeOffset').onSaved.listen((e) {
      final v = e.snapshot.value;
      if (v is num && mounted) setState(() => _serverOffset = v.toInt());
    });
    // تحديث العدّاد وحذف المنتهي كل دقيقة
    _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_canRead) MessageCleanup.purgeGroup(widget.groupId);
      if (mounted) setState(() {});
    });
    _refreshMyRole();
    _roleTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refreshMyRole());
  }

  // دور المستخدم وحظره من الخادم، يُحدَّث عند الفتح وكل 30 ثانية. عند فشل الاتصال تبقى الحالة كما هي
  Future<void> _refreshMyRole() async {
    final role = await fetchMyRoleOnServer(widget.groupId);
    if (!mounted || role == 'unknown') return;
    _banned = role == 'banned';
    _member = role != null && role != 'banned';
    _myRole = role ?? 'member';
    _maybeWelcome();
    _updateAccess();
  }

  // ---------- الرسائل المحفوظة على الجهاز: تظهر فوراً قبل وصول بيانات الخادم
  // المعرّف في جدول الرسائل يبدأ بـ g_ حتى لا يختلط مع محادثات الأفراد
  String get _cacheKey => 'g_${widget.groupId}';
  // كل ما يُعرض: رسائل الخادم + القديمة المحفوظة على الجهاز
  final Map<String, Map<String, dynamic>> _history = {};
  List<Map<String, dynamic>> _historyList = [];

  bool _isArchived(Map<String, dynamic>? m) =>
      m != null && MessageCleanup.isExpired(m['time'], _nowMs);

  void _sortHistory() {
    _historyList = _history.values.toList()
      ..sort((a, b) =>
          ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));
  }

  // ما اختفى من الخادم قبل انتهاء مدته حُذف فعلاً، وما انتهت مدته يبقى
  void _mergeServer(List<Map<String, dynamic>> list) {
    final ids = list.map((m) => m['id']).toSet();
    _history.removeWhere((id, m) => !ids.contains(id) && !_isArchived(m));
    for (final m in list) {
      _history[m['id'] as String] = m;
    }
    _sortHistory();
  }

  Future<void> _loadGroupCache() async {
    try {
      final cached =
          await AppDatabase.instance.messages(_myUid, _cacheKey);
      if (!mounted || cached.isEmpty) return;
      setState(() {
        for (final m in cached) {
          _history.putIfAbsent(m['id'] as String, () => m);
        }
        _sortHistory();
      });
    } catch (_) {}
  }

  // حذف رسالة لم تعد على الخادم من هذا الجهاز
  Future<void> _deleteLocal(String id) async {
    await AppDatabase.instance.deleteMessage(_myUid, _cacheKey, id);
    if (!mounted) return;
    setState(() {
      _history.remove(id);
      _sortHistory();
    });
  }

  Future<void> _saveGroupCache(List<Map<String, dynamic>> list) async {
    try {
      // لا نعتبر القائمة كاملة (فنحذف المحفوظ الأقدم) إلا ونحن متصلون
      final complete = list.length < 100 &&
          (await _db.ref('.info/connected').onSaved.first).snapshot.value ==
              true;
      await AppDatabase.instance
          .saveMessages(_myUid, _cacheKey, list, complete: complete);
    } catch (_) {
      // فشل التخزين المحلي لا يوقف الجروب
    }
  }

  // ---------- رسائل الجروب من الخادم
  StreamController<_GroupMessages>? _messagesCtl;
  StreamSubscription<Map<String, dynamic>>? _groupEvSub;
  Timer? _groupPoll;

  // تحويل شكل الخادم إلى الشكل الذي تعمل به الشاشة
  Map<String, dynamic> _fromServer(Map<String, dynamic> r) => {
        'id': r['id'],
        'sender': r['sender'],
        'text': r['text'],
        'time': (r['time'] as num).toInt(),
        if (r['reply_to'] != null) 'replyTo': r['reply_to'],
        if (r['sticker'] == true) 'sticker': true,
        if (r['edited'] == true) 'edited': true,
        'seen': r['seen'] == true,
        'delivered': r['delivered'] == true,
      };

  Future<void> _refreshFromServer() async {
    final rows = await fetchGroupMessagesOnServer(widget.groupId);
    final ctl = _messagesCtl;
    if (rows == null || !mounted || ctl == null || ctl.isClosed) return;
    final list = rows.map(_fromServer).toList()
      ..sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
    final parsed =
        _GroupMessages(list, {for (final m in list) m['id'] as String: m});
    _saveGroupCache(list);
    _mergeServer(list);
    _markReadIfNew(parsed);
    _incomingSounds.check(list, _myUid);
    ctl.add(parsed);
  }

  Future<void> _refreshPins() async {
    final out = await fetchGroupPinsOnServer(widget.groupId);
    if (out != null && mounted) setState(() => _pins = activePins(out));
  }

  Future<void> _refreshReactions() async {
    final out = await fetchGroupReactionsOnServer(widget.groupId);
    if (out != null && mounted) setState(() => _reactions = out);
  }

  void _stopServerMessages() {
    _groupEvSub?.cancel();
    _groupEvSub = null;
    _groupPoll?.cancel();
    _groupPoll = null;
    _messagesCtl?.close();
    _messagesCtl = null;
  }

  // ---------- تحليل الرسائل وترتيبها مرة واحدة لكل حدث
  _GroupMessages _parseMessages(DatabaseEvent event) {
    final raw = event.snapshot.value;
    final list = raw is Map
        ? (raw.entries.map((e) {
            return <String, dynamic>{
              'id': e.key as String,
              ...Map<String, dynamic>.from(e.value as Map),
            };
          }).toList()
          ..sort((a, b) =>
              ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int)))
        : <Map<String, dynamic>>[];
    return _GroupMessages(list, {for (final m in list) m['id'] as String: m});
  }

  // فتح الرسائل عند الانضمام، وإغلاقها عند المغادرة أو الطرد
  void _updateAccess() {
    if (!mounted) return;
    _recomputeCooldown();
    if (_canRead && _messagesStream == null) {
      // الرسائل من الخادم الخاص: تُجلب عند الفتح، وتُعاد عند حدث group، ومع احتياط دوري
      _messagesCtl = StreamController<_GroupMessages>();
      _messagesStream = _messagesCtl!.stream;
      _loadGroupCache();
      _refreshFromServer();
      _refreshReactions();
      _refreshPins();
      _groupEvSub ??= ChatStream.groupEvents.listen((e) {
        if (e['groupId'] == widget.groupId) {
          _refreshFromServer();
          _refreshReactions();
          _refreshPins();
        }
      });
      _groupPoll ??=
          Timer.periodic(const Duration(seconds: 15), (_) => _refreshFromServer());
      _listenTyping();
      MessageCleanup.purgeGroup(widget.groupId);
      Unread.markGroupRead(widget.groupId);
    } else if (!_canRead && _messagesStream != null) {
      _messagesStream = null;
      _stopServerMessages();
      _typingSub?.cancel();
      _typingSub = null;
      _typingUids = [];
      _typingNotifier.value = const [];
    }
    setState(() {});
  }

  // الجروب مفتوح الآن: كل رسالة جديدة تُعلَّم مقروءة فوراً
  String? _lastMarkedId;
  void _markReadIfNew(_GroupMessages r) {
    if (!mounted || r.list.isEmpty) return;
    final last = r.list.last['id'] as String;
    if (last == _lastMarkedId) return;
    _lastMarkedId = last;
    Unread.markGroupRead(widget.groupId);
  }

  // من يكتب الآن في الجروب (غيري)
  void _listenTyping() {
    _typingSub?.cancel();
    _typingSub = ChatStream.groupTypingEvents.listen((e) {
      if (e['groupId'] != widget.groupId) return;
      final from = '${e['from']}';
      if (from == _myUid) return;
      _typingTimers[from]?.cancel();
      if (e['typing'] == true) {
        _typingTimers[from] = Timer(const Duration(seconds: 5), () {
          _typingTimers.remove(from);
          _publishTyping();
        });
      } else {
        _typingTimers.remove(from);
      }
      _publishTyping();
    });
  }

  void _publishTyping() {
    final uids = _typingTimers.keys.toList();
    _typingUids = uids;
    _typingNotifier.value = uids;
  }

  @override
  void dispose() {
    // عند الخروج من الجروب تُعلَّم الرسائل مقروءة
    Unread.markGroupRead(widget.groupId);
    _groupListCtl.dispose();
    _stopServerMessages();
    _meVerSub?.cancel();
    _meStyleSub?.cancel();
    _meStyleSub?.cancel();
    _chatBanSub?.cancel();
    _muteSub?.cancel();
    _slowSub?.cancel();
    _lastSub?.cancel();
    _cooldownTimer?.cancel();
    _cooldown.dispose();
    _savedSub?.cancel();
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      saveDraft(_myUid, widget.groupId, _controller.text);
      saveServerGroupDraft(widget.groupId, _controller.text);
    }
    _draftSub?.cancel();
    _ownerSub?.cancel();
    _offsetSub?.cancel();
    _expiryTimer?.cancel();
    _roleTimer?.cancel();
    _memberSub?.cancel();
    _bannedSub?.cancel();
    _typingSub?.cancel();
    _typingTimer?.cancel();
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    sendGroupTypingOnServer(widget.groupId, false);
    _controller.dispose();
    _format.dispose();
    _typingNotifier.dispose();
    super.dispose();
  }

  // ---------- تحديد عدة رسائل ----------
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;
  // الرسائل المعروضة حالياً (تُحدَّث مع كل رسم للقائمة)
  List<Map<String, dynamic>> _visibleMessages = [];

  // ---------- الانتقال إلى الرسالة الأصلية من اقتباس الرد ----------
  final ScrollController _groupListCtl = ScrollController();
  // رسائل الجروب في طور الإرسال أو فشلت: تظهر في القائمة مع حالتها
  final List<Map<String, dynamic>> _outbox = [];
  final Map<String, GlobalKey> _itemKeys = {};
  String? _flashId;
  int _flashTick = 0;
  bool _jumping = false;

  GlobalKey _keyFor(String id) => _itemKeys.putIfAbsent(id, () => GlobalKey());

  // ينتقل إلى الرسالة الأصلية ثم يبرزها بوميض لطيف
  Future<void> _jumpToMessage(String id) async {
    if (_jumping) return;
    final list = _visibleMessages;
    final idx = list.lastIndexWhere((m) => m['id'] == id);
    final ctl = _groupListCtl;
    if (idx < 0 || !ctl.hasClients) {
      _showMessage('الرسالة الأصلية غير متوفرة');
      return;
    }
    _jumping = true;
    try {
      // القائمة معكوسة: الرسالة بترتيب عرضها من الأسفل
      final displayIndex = list.length - 1 - idx;
      for (var attempt = 0; attempt < 4; attempt++) {
        final ctx = _keyFor(id).currentContext;
        if (ctx != null) {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            alignment: 0.4,
          );
          break;
        }
        // الرسالة خارج ما بُني من القائمة: نقترب منها بتقدير الارتفاع المتوسط
        final maxExtent = ctl.position.maxScrollExtent;
        final avg = maxExtent / math.max(1, list.length);
        ctl.jumpTo((displayIndex * avg).clamp(0.0, maxExtent));
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted) return;
      setState(() {
        _flashId = id;
        _flashTick++;
      });
      Future.delayed(const Duration(milliseconds: 1300), () {
        if (mounted && _flashId == id) setState(() => _flashId = null);
      });
    } finally {
      _jumping = false;
    }
  }

  void _toggleSel(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _clearSel() => setState(() => _selected.clear());

  List<Map<String, dynamic>> _selectedMsgs() {
    final list =
        _visibleMessages.where((m) => _selected.contains(m['id'])).toList();
    list.sort((a, b) =>
        ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));
    return list;
  }

  bool _isTextMsg(Map<String, dynamic> m) =>
      stickerFileOf('${m['text'] ?? ''}') == null &&
      !isMediaText('${m['text'] ?? ''}');

  PreferredSizeWidget _selectionBar() {
    final msgs = _selectedMsgs();
    // المالك والمشرف يحذفان أي رسالة، والعضو يحذف رسائله فقط
    final canDelete = msgs.any((m) => m['sender'] == _myUid || _canManage);
    return AppBar(
      backgroundColor: const Color(0xFF1B3A6B),
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        tooltip: 'إلغاء التحديد',
        icon: const Icon(Icons.close_rounded),
        onPressed: _clearSel,
      ),
      title: StreamBuilder<DatabaseEvent>(
        stream: _groupStream,
        initialData: _lastGroupEvent,
        builder: (context, gSnap) {
          if (gSnap.data != null) _lastGroupEvent = gSnap.data;
          final g = GroupInfo.fromValue(
              widget.groupId, gSnap.data?.snapshot.value);
          // الجروب يبقى ظاهراً (صورته واسمه) أثناء التحديد، وعدد الرسائل تحت الاسم
          return Row(
            children: [
              GroupAvatar(gid: widget.groupId, radius: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      g.shownName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${_selected.length} محددة',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      actions: [
        IconButton(
          tooltip: 'نسخ',
          icon: const Icon(Icons.copy_rounded),
          onPressed: _bulkCopy,
        ),
        IconButton(
          tooltip: 'إعادة توجيه',
          icon: const Icon(Icons.forward_rounded),
          onPressed: _bulkForward,
        ),
        IconButton(
          tooltip: 'حفظ بنجمة',
          icon: const Icon(Icons.star_rounded),
          onPressed: _bulkSave,
        ),
        if (canDelete)
          IconButton(
            tooltip: 'حذف الرسائل المحددة',
            icon: const Icon(Icons.delete_rounded),
            onPressed: _bulkDelete,
          ),
      ],
    );
  }

  void _bulkCopy() {
    final texts = _selectedMsgs()
        .where(_isTextMsg)
        .map((m) => '${m['text'] ?? ''}')
        .toList();
    if (texts.isEmpty) {
      _showMessage('لا يوجد نص لنسخه في التحديد');
      return;
    }
    Clipboard.setData(ClipboardData(text: texts.join('\n')));
    _clearSel();
    _showMessage('تم نسخ ${texts.length} رسالة');
  }

  Future<void> _bulkForward() async {
    final texts = _selectedMsgs()
        .where(_isTextMsg)
        .map((m) => '${m['text'] ?? ''}')
        .toList();
    if (texts.isEmpty) {
      _showMessage('لا يوجد نص لتوجيهه في التحديد');
      return;
    }
    final joined = texts.join('\n');
    if (joined.length > 2000) {
      _showMessage('النص المجمّع أطول من الحد المسموح (2000 حرف)');
      return;
    }
    _clearSel();
    await forwardMessage(context, joined);
  }

  Future<void> _bulkSave() async {
    final msgs = _selectedMsgs().where(_isTextMsg).toList();
    if (msgs.isEmpty) {
      _showMessage('لا توجد رسائل نصية لحفظها');
      return;
    }
    String name = 'جروب';
    try {
      final v = (await _db.ref('groups/${widget.groupId}/name').get()).value;
      if (v is String && v.trim().isNotEmpty) name = v.trim();
    } catch (_) {}
    var failed = 0;
    String? firstErr;
    for (final m in msgs) {
      final err = await setSavedMessage(
        uid: _myUid,
        message: m,
        saved: true,
        isGroup: true,
        srcId: widget.groupId,
        srcName: name,
      );
      if (err != null) {
        failed++;
        firstErr ??= err;
      }
    }
    _clearSel();
    _showMessage(failed == 0
        ? 'تم حفظ ${msgs.length} رسالة بنجمة'
        : (msgs.length == 1 ? firstErr! : '$firstErr — فشل $failed من ${msgs.length}'));
  }

  Future<void> _bulkDelete() async {
    final mine = _selectedMsgs()
        .where(
            (m) => m['sender'] == _myUid || _canManage || _isArchived(m))
        .toList();
    if (mine.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف ${mine.length} رسالة'),
        content: const Text(
            'هل تريد حذف الرسائل المحددة؟ لن تُحذف الرسائل التي لا تملك صلاحية حذفها.'),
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
    if (ok != true) return;
    await Future.wait(mine.map((m) async {
      final id = m['id'] as String;
      if (_isArchived(m)) return _deleteLocal(id);
      await deleteGroupMessageOnServer(widget.groupId, id);
    }));
    _clearSel();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _typingSent = false;
  final IncomingSoundTracker _incomingSounds = IncomingSoundTracker();

  // ---------- المسودات ----------
  Timer? _draftTimer;
  StreamSubscription<DatabaseEvent>? _draftSub;
  bool _draftRestored = false;

  // يحفظ المسودة بعد توقف الكتابة 800 ملّي ثانية
  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      saveDraft(_myUid, widget.groupId, _controller.text);
      saveServerGroupDraft(widget.groupId, _controller.text);
    });
  }

  void _onTyping(String _) {
    _scheduleDraft();
    // الكتابة تُرسل مرة واحدة فقط، لا عند كل حرف
    if (!_typingSent) {
      _typingSent = true;
      sendGroupTypingOnServer(widget.groupId, true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _typingSent = false;
      sendGroupTypingOnServer(widget.groupId, false);
    });
  }

  Future<void> _send({String? sticker, String? presetText}) async {
    final text = presetText ??
        (sticker != null
            ? stickerMarker(sticker)
            : _format.wrap(_controller.text.trim()));
    if (text.isEmpty) return;
    if (_chatBanned) {
      _showMessage('تم حظرك من الدردشة في الجروبات');
      return;
    }
    if (_muted) {
      _showMessage('أنت مكتوم في هذا الجروب مؤقتاً');
      return;
    }
    if (_slowApplies && _cooldown.value > 0) {
      _showMessage(
          'الوضع البطيء مفعّل، انتظر ${_cooldown.value} ثانية قبل الرسالة التالية');
      return;
    }
    // فلتر الكلمات المحظورة: للأعضاء فقط، والمالك والمشرفون معفون
    var outText = text;
    if (sticker == null && presetText == null && !_canManage) {
      final filter = await WordFilter.load(widget.groupId);
      if (filter != null) {
        final filtered = filter.apply(text);
        if (filtered == null) {
          // المنع يُبقي النص في الحقل ليعدّله العضو
          _showMessage('الرسالة تحتوي على كلمة غير مسموحة في هذا الجروب');
          return;
        }
        outText = filtered;
      }
    }
    final reply = _replyTo;
    if (sticker == null && presetText == null) {
      _controller.clear();
      // التنسيق المختار يخص هذه الرسالة فقط
      _format.clear();
      // أُرسلت الرسالة، فالمسودة لم تعد لازمة
      _draftTimer?.cancel();
      saveDraft(_myUid, widget.groupId, '');
      saveServerGroupDraft(widget.groupId, '');
    }
    setState(() => _replyTo = null);

    _typingTimer?.cancel();
    _typingSent = false;
    sendGroupTypingOnServer(widget.groupId, false);

    final localId =
        '${DateTime.now().microsecondsSinceEpoch}${_myUid.substring(0, 6)}';
    final item = <String, dynamic>{
      'id': localId,
      'sender': _myUid,
      'text': outText,
      if (reply != null) 'replyTo': reply['id'],
      'time': DateTime.now().millisecondsSinceEpoch,
      'pendingState': 'sending',
    };
    // تظهر الرسالة فوراً بحالة "جارٍ الإرسال"
    _outbox.add(item);
    ChatSounds.sent();
    if (mounted) setState(() {});
    await _deliverGroup(item);
  }

  // يرسل رسالة من قائمة الانتظار بالمفتاح نفسه، فلا تتكرر عند إعادة المحاولة
  Future<void> _deliverGroup(Map<String, dynamic> item) async {
    final id = item['id'] as String;
    try {
      // الإرسال إلى الخادم الخاص، والوضع البطيء يُفرض هناك
      final ok = await sendGroupMessageOnServer(
        widget.groupId,
        id,
        item['text']?.toString() ?? '',
        replyTo: item['replyTo']?.toString(),
      );
      if (!ok) throw Exception('send failed');
      _lastSentMs = _nowMs;
      _recomputeCooldown();
    } catch (e) {
      // فشل أو انقطع الاتصال أو الوضع البطيء: تبقى الرسالة بحالة فشل لإعادة المحاولة
      item['pendingState'] = 'failed';
      if (mounted) setState(() {});
      if (_slowApplies) {
        _showMessage('الوضع البطيء مفعّل، انتظر قليلاً ثم أعد المحاولة');
      }
      return;
    }
    item['pendingState'] = 'sent';
    if (mounted) setState(() {});
    unlockAchievement('first_message');
        // تتبع الإحصائيات: عدّاد الرسائل ونشطو اليوم
    recordGroupMessage(widget.groupId, _myUid);
    // الستريك: يُسجَّل فقط إن فعّله المطور لهذا الجروب
    recordStreakMessage(chatId: widget.groupId, myUid: _myUid);
  }

  // إعادة إرسال رسالة فشلت دون إعادة كتابتها
  Future<void> _retryGroup(Map<String, dynamic> item) async {
    final i = _outbox.indexWhere((o) => o['id'] == item['id']);
    if (i < 0) return;
    final live = _outbox[i];
    live['pendingState'] = 'sending';
    if (mounted) setState(() {});
    await _deliverGroup(live);
  }

  Future<void> _join() async {
    try {
      if (_isPrivate) {
        await requestJoin(widget.groupId);
      } else {
        await joinGroup(widget.groupId);
      }
    } on FirebaseException catch (e) {
      _showMessage('تعذر الانضمام: ${e.message ?? e.code}');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  // اختيار ملصق من لوحة الملصقات وإرساله فوراً
  Future<void> _pickAndSend() async {
    final file = await pickSticker(context);
    if (file == null || !mounted) return;
    await _send(sticker: file);
  }

  // اختيار صورة أو فيديو أو تسجيل صوت ورفعه ثم إرساله
  Future<void> _attachMedia() async {
    if (_chatBanned || _muted) {
      _showMessage(_chatBanned
          ? 'تم حظرك من الدردشة في الجروبات'
          : 'أنت مكتوم في هذا الجروب مؤقتاً');
      return;
    }
    if (_slowApplies && _cooldown.value > 0) {
      _showMessage('الوضع البطيء مفعّل، انتظر ${_cooldown.value} ثانية');
      return;
    }
    final media = await pickMediaMessage(context);
    if (media == null || !mounted) return;
    await _send(presetText: media);
  }

  // إنشاء استطلاع في الجروب ثم إرساله كرسالة
  Future<void> _createPollAndSend() async {
    if (_chatBanned || _muted) {
      _showMessage(_chatBanned
          ? 'تم حظرك من الدردشة في الجروبات'
          : 'أنت مكتوم في هذا الجروب مؤقتاً');
      return;
    }
    final draft = await showCreatePollSheet(context);
    if (draft == null || !mounted) return;
    try {
      final marker = await createPoll(widget.groupId, draft);
      if (!mounted) return;
      await _send(presetText: marker);
    } on FirebaseException catch (e) {
      _showMessage('تعذر إنشاء الاستطلاع: ${e.message ?? e.code}');
    }
  }

  // قائمة منبثقة وسط الشاشة: نسخ، إبلاغ، تعديل (لرسائلي)، وحذف (لرسائلي أو للمدير)
  // ---------- الترجمة ----------
  // الحالة لكل رسالة: المفتاح معرّف الرسالة مع نصها
  final Map<String, TranslationState> _tr = {};

  Future<void> _runTranslation(String key, String text) async {
    setState(() => _tr[key] = TranslationState(status: TranslationStatus.loading));
    try {
      final out = await translateText(text);
      if (!mounted) return;
      setState(() => _tr[key] = TranslationState(
          status: TranslationStatus.done, text: out, open: true));
    } catch (_) {
      if (!mounted) return;
      setState(() => _tr[key] = TranslationState(status: TranslationStatus.error));
    }
  }

  // من قائمة الضغط المطوّل: ترجمة أول مرة، ثم إظهار/إخفاء البطاقة
  void _toggleTranslation(Map<String, dynamic> m) {
    final key = translationKey(m);
    final cur = _tr[key];
    if (cur == null || cur.status == TranslationStatus.error) {
      _runTranslation(key, '${m['text'] ?? ''}');
      return;
    }
    if (cur.status == TranslationStatus.loading) return;
    setState(() => cur.open = !cur.open);
  }

  Widget _translationFor(Map<String, dynamic> m) {
    final key = translationKey(m);
    final st = _tr[key];
    if (st == null || !st.open) return const SizedBox.shrink();
    return TranslationCard(
      state: st,
      onRetry: () => _runTranslation(key, '${m['text'] ?? ''}'),
      onClose: () => setState(() => st.open = false),
    );
  }

  void _showMessageOptions(Map<String, dynamic> m, bool isMe) {
    // الوسائط تُعامل كالملصق: بلا نسخ أو ترجمة أو تعديل
    final isSticker = stickerFileOf(m['text'] ?? '') != null ||
        isMediaText('${m['text'] ?? ''}');
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('خيارات الرسالة'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              _toggleSel(m['id'] as String);
            },
            child: const Row(children: [
              Icon(Icons.check_circle_outline),
              SizedBox(width: 12),
              Text('تحديد'),
            ]),
          ),
          if (!isSticker && pollIdOf('${m['text'] ?? ''}') == null)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: '${m['text'] ?? ''}'));
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ النص')));
              },
              child: const Row(children: [
                Icon(Icons.copy),
                SizedBox(width: 12),
                Text('نسخ'),
              ]),
            ),
          if (!isSticker &&
              pollIdOf('${m['text'] ?? ''}') == null &&
              '${m['text'] ?? ''}'.trim().isNotEmpty)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _toggleTranslation(m);
              },
              child: const Row(children: [
                Icon(Icons.translate_rounded),
                SizedBox(width: 12),
                Text('ترجمة'),
              ]),
            ),
          SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                forwardMessage(context, '${m['text'] ?? ''}');
              },
              child: const Row(children: [
                Icon(Icons.forward),
                SizedBox(width: 12),
                Text('إعادة توجيه'),
              ]),
            ),
          if (!isMe && _member == true)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                reportMessage(context,
                    message: m, chatId: widget.groupId, isGroup: true);
              },
              child: const Row(children: [
                Icon(Icons.flag_outlined),
                SizedBox(width: 12),
                Text('إبلاغ'),
              ]),
            ),
          if (isMe && _member == true && !isSticker && !_isArchived(m) &&
              pollIdOf('${m['text'] ?? ''}') == null)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _editMessage(m);
              },
              child: const Row(children: [
                Icon(Icons.edit),
                SizedBox(width: 12),
                Text('تعديل'),
              ]),
            ),
          if (!isSticker)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _toggleSave(m);
              },
              child: Row(children: [
                Icon(_savedIds.contains(m['id'] as String)
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                    color: Colors.amber),
                const SizedBox(width: 12),
                Text(_savedIds.contains(m['id'] as String)
                    ? 'إزالة من المحفوظات'
                    : 'حفظ بنجمة'),
              ]),
            ),
          if (_canManage && _member == true && !isSticker && !_isArchived(m))
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _togglePin(m);
              },
              child: Row(children: [
                Icon(_isPinned(m['id'] as String)
                    ? Icons.push_pin_outlined
                    : Icons.push_pin),
                const SizedBox(width: 12),
                Text(_isPinned(m['id'] as String) ? 'إلغاء التثبيت' : 'تثبيت'),
              ]),
            ),
          if (isMe || _canManage || _isArchived(m))
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _deleteMessage(m);
              },
              child: const Row(children: [
                Icon(Icons.delete),
                SizedBox(width: 12),
                Text('حذف'),
              ]),
            ),
        ],
      ),
    );
  }

  // بحث في آخر 500 رسالة من الجروب (تُجلب من قاعدة البيانات عند البحث)
  Future<void> _searchGroupMessages() async {
    final controller = TextEditingController();
    List<Map<String, dynamic>> all = [];
    try {
      final rows = await fetchGroupMessagesOnServer(widget.groupId);
      if (rows == null) throw Exception('تعذر الاتصال بالخادم');
      all = rows.map(_fromServer).toList();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر البحث: $e')));
      }
      return;
    }
    if (!mounted) return;
    // الرسائل القديمة المحفوظة على الجهاز تدخل في البحث أيضاً
    final found = all.map((m) => m['id']).toSet();
    all = [
      ..._historyList.where((m) => _isArchived(m) && !found.contains(m['id'])),
      ...all,
    ];

    String query = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final q = query.trim().toLowerCase();
          final results = q.isEmpty
              ? <Map<String, dynamic>>[]
              : all
                  .where((m) =>
                      stickerFileOf(m['text'] ?? '') == null &&
                      !isMediaText('${m['text'] ?? ''}') &&
                      '${m['text'] ?? ''}'.toLowerCase().contains(q))
                  .toList()
                  .reversed
                  .toList();
          return AlertDialog(
            title: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'ابحث في الجروب'),
              onChanged: (v) => setD(() => query = v),
            ),
            content: SizedBox(
              width: double.maxFinite,
              height: 320,
              child: q.isEmpty
                  ? const Center(child: Text('اكتب كلمة للبحث'))
                  : results.isEmpty
                      ? const Center(child: Text('لا توجد نتائج'))
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (_, i) {
                            final m = results[i];
                            return ListTile(
                              dense: true,
                              title: Text(
                                '${m['text'] ?? ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                MessageCleanup.sentTime(m['time'], _nowMs),
                                style: const TextStyle(fontSize: 11),
                              ),
                            );
                          },
                        ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _editMessage(Map<String, dynamic> m) async {
    final editController =
        TextEditingController(text: (m['text'] ?? '') as String);
    final newText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل الرسالة'),
        content: TextField(controller: editController, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, editController.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (newText == null || newText.isEmpty || newText == m['text']) return;
    try {
      final ok = await editGroupMessageOnServer(
          widget.groupId, m['id'] as String, newText);
      if (!ok) _showMessage('تعذر تعديل الرسالة');
    } catch (e) {
      _showMessage('تعذر تعديل الرسالة: $e');
    }
  }

  Future<void> _deleteMessage(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الرسالة'),
        content: const Text('هل تريد حذف هذه الرسالة؟'),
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
    if (ok != true) return;
    if (_isArchived(m)) {
      await _deleteLocal(m['id'] as String);
      return;
    }
    try {
      final ok = await deleteGroupMessageOnServer(widget.groupId, m['id'] as String);
      if (!ok) {
        _showMessage('تعذر حذف الرسالة');
        return;
      }
      // حذف رسالة عضو آخر إجراء إدارة يُسجَّل باسم المشرف
      if (m['sender'] != _myUid) {
        await logGroupAction(widget.groupId,
            action: 'delete_message', target: '${m['sender'] ?? ''}');
      }
    } catch (e) {
      _showMessage('تعذر حذف الرسالة: $e');
    }
  }

  // ---------- الواجهة ----------

  Widget _title() {
    return InkWell(
      onTap: () async {
        final navigator = Navigator.of(context);
        final deleted = await navigator.push<bool>(
          sharedAxisRoute<bool>(
            GroupInfoScreen(groupId: widget.groupId),
          ),
        );
        // رجوع تلقائي بعد حذف الجروب
        if (deleted == true && mounted) navigator.pop();
      },
      child: StreamBuilder<DatabaseEvent>(
        stream: _groupStream,
        // يُعاد بناء العنوان عند الرجوع من وضع التحديد، فنعرض آخر بيانات معروفة
        // فوراً بدل أن يظهر العنوان فارغاً حتى يصل أول حدث
        initialData: _lastGroupEvent,
        builder: (context, gSnap) {
          if (gSnap.data != null) _lastGroupEvent = gSnap.data;
          final g = GroupInfo.fromValue(
              widget.groupId, gSnap.data?.snapshot.value);
          return Row(
            children: [
              GroupAvatar(gid: widget.groupId, radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: NameWithBadge(
                            name: g.shownName,
                            verified: g.verified,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // شعلة الستريك للجروب (تظهر فقط إن فعّلها المطور)
                        StreakBadge(
                          chatId: widget.groupId,
                          myUid: _myUid,
                          size: 16,
                        ),
                      ],
                    ),
                    ValueListenableBuilder<List<String>>(
                      valueListenable: _typingNotifier,
                      builder: (_, __, ___) => _status(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // السطر تحت اسم الجروب: من يكتب الآن، أو عدد الأعضاء
  Widget _status() {
    const style = TextStyle(fontSize: 12, color: Colors.white70);
    return StreamBuilder<DatabaseEvent>(
      stream: _membersStream,
      builder: (context, mSnap) {
        if (_typingUids.length == 1) {
          return UserLive(
            uid: _typingUids.first,
            builder: (context, u) =>
                TypingLabel(text: u.shownName, style: style),
          );
        }
        if (_typingUids.length > 1) {
          return TypingLabel(text: '${_typingUids.length} أعضاء', style: style);
        }
        // عدد الأعضاء والمتصلين الآن، ويتحدثان تلقائياً
        return GroupOnlineText(gid: widget.groupId, style: style);
      },
    );
  }

  // فقاعة الكتابة أسفل الرسائل مع صورة من يكتب
  Widget _typingBubble() {
    return ModernTypingBubble(
      visible: _typingUids.isNotEmpty,
      avatar: _typingUids.isEmpty
          ? null
          : UserLive(
              uid: _typingUids.first,
              builder: (context, u) => UserAvatar(user: u, radius: 12),
            ),
    );
  }

  // اقتباس الرد داخل الفقاعة: اسم صاحب الرسالة الأصلية يُجلب من ملفه
  Widget _quoteFor(
      Map<String, dynamic> m, Map<String, Map<String, dynamic>> byId) {
    final t = byId[m['replyTo'] as String];
    if (t == null) return const ReplyQuote(target: null);
    return UserLive(
      uid: '${t['sender'] ?? ''}',
      builder: (context, u) => ReplyQuote(
        target: t,
        nameOf: (_) => u.shownName,
        onTap: () => _jumpToMessage(m['replyTo'] as String),
      ),
    );
  }

  Widget _messageItem(
      Map<String, dynamic> m, Map<String, Map<String, dynamic>> byId) {
    final sender = (m['sender'] ?? '') as String;
    final isMe = sender == _myUid;

    // فقاعة الرسالة: حسب المظهر المختار للمرسل، والموثق يحصل على الفقاعة الفاخرة
    Widget bubbleFor(bool verified, String? styleId, {Widget? header}) => SwipeToReply(
      isMe: isMe,
      enabled: !_selecting &&
          stickerFileOf(m['text'] ?? '') == null &&
          !hasSpoiler('${m['text'] ?? ''}') &&
          pollIdOf('${m['text'] ?? ''}') == null,
      onReply: () => setState(() => _replyTo = m),
      child: GestureDetector(
      onTap: () => _selecting
          ? _toggleSel(m['id'] as String)
          : _showReactPicker(m),
      onLongPress: () => _showMessageOptions(m, isMe),
      child: pollIdOf('${m['text'] ?? ''}') != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (header != null) header,
                PollCard(
                  groupId: widget.groupId,
                  pollId: pollIdOf('${m['text'] ?? ''}')!,
                ),
              ],
            )
          : stickerFileOf(m['text'] ?? '') != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (header != null) header,
                messageBody(m['text'] ?? ''),
              ],
            )
          : ChatBubbleFrame(
        verified: verified,
        isMe: isMe,
        styleId: styleId,
                fresh: isFreshMessage(m['time'], _nowMs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (header != null) header,
            if (m['replyTo'] is String) _quoteFor(m, byId),
            if (m['forwarded'] == true)
              const Text(
                'مُعاد توجيهها',
                style: TextStyle(
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                    color: Colors.grey),
              ),
            messageBody(m['text'] ?? '',
                textDirection: TextDirection.rtl,
                scope: m['id'] as String?),
            _translationFor(m),
            if (m['edited'] == true)
              const Text(
                'معدّلة',
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
          ],
        ),
      ),
      ),
    );

    // الوقت المتبقي على حذف الرسالة
    final timeLeft = Padding(
      padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            MessageCleanup.sentTime(m['time'], _nowMs),
            style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 8),
          if (_selecting) ...[
            Icon(
              _selected.contains(m['id'])
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: _selected.contains(m['id'])
                  ? Colors.lightBlueAccent
                  : Colors.grey,
            ),
            const SizedBox(width: 6),
          ],
          if (_savedIds.contains(m['id'] as String)) ...[
            savedStarIcon,
            const SizedBox(width: 4),
          ],
          if (_isArchived(m)) ...[
            const Text(
              'محفوظة على جهازك',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ],
      ),
    );

    if (isMe) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [bubbleFor(_meVerified, _meStyle), _reactionRow(m['id'] as String), timeLeft],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: UserLive(
        uid: sender,
        builder: (context, u) {
          // رسائل الآخرين على اليمين: الفقاعة ثم الصورة من اليمين
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              UserAvatar(user: u, radius: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bubbleFor(
                      u.verified || u.goldVerified,
                      u.bubbleStyle,
                                            header:
                      // اسم المرسل داخل الفقاعة (يفتح ملفه الشخصي)
                      // بدون Align حتى لا تتمدد الفقاعة بعرض الشاشة
                      GestureDetector(
                        onTap: () => openUserProfile(context, sender),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 1),
                          child: NameWithBadge(
                            name: u.shownName,
                            verified: u.verified, goldVerified: u.goldVerified, tier: u.tier, badgeHidden: u.badgeHidden,
                            badgeSize: 13,
                            nameColor: u.nameTint,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              // الأبيض فقط في فقاعة الموثق الداكنة، والأسود في الباقي
                              color: (u.verified || u.goldVerified) && u.bubbleStyle == 'royal'
                                  ? Colors.white
                                  : const Color(0xFF111111),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _reactionRow(m['id'] as String),
                    timeLeft,
                  ],
                ),
              ),
              const SizedBox(width: 40),
            ],
          ),
          );
        },
      ),
    );
  }

  Widget _inputBar() {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _replyBar(),
          _slowBanner(),
          _groupToolbar(),
          _composer(),
        ],
      ),
    );
  }

  Widget _replyBar() {
    final r = _replyTo;
    if (r == null) return const SizedBox.shrink();
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(child: ReplyQuote(target: r)),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  // شريط أزرار فوق شريط الكتابة: الردود السريعة والملصقات والاستطلاع
  Future<void> _openQuickReplies() async {
    final picked = await showQuickRepliesSheet(
      context,
      uid: _myUid,
      currentDraft: _controller.text,
    );
    if (picked != null && mounted) {
      insertQuickReply(_controller, picked);
      _onTyping(_controller.text);
    }
  }

  // زر + يُظهر بقية أدوات الشريط (الردود السريعة والاستطلاع)
  bool _moreTools = false;

  Widget _groupToolbar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'ملصقات',
            color: Colors.white70,
            icon: const Icon(Icons.emoji_emotions_rounded),
            onPressed: _pickAndSend,
          ),
          IconButton(
            tooltip: 'إرفاق',
            color: Colors.white70,
            icon: const Icon(Icons.attach_file_rounded),
            onPressed: _attachMedia,
          ),
          IconButton(
            tooltip: _moreTools ? 'إخفاء' : 'المزيد',
            color: Colors.white70,
            icon: AnimatedRotation(
              turns: _moreTools ? 0.125 : 0,
              duration: const Duration(milliseconds: 200),
              child: const Icon(Icons.add_circle_outline_rounded),
            ),
            onPressed: () => setState(() => _moreTools = !_moreTools),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: AlignmentDirectional.centerStart,
            child: _moreTools
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QuickRepliesButton(onPressed: _openQuickReplies),
                      if (_canManage)
                        IconButton(
                          tooltip: 'استطلاع',
                          color: Colors.white70,
                          icon: const Icon(Icons.poll_rounded),
                          onPressed: _createPollAndSend,
                        ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  // شريط أزرار التنسيق مفتوح
  bool _formatOpen = false;

  // التنسيق المختار للرسالة القادمة (بلا رموز في حقل الكتابة)
  final ComposerFormat _format = ComposerFormat();

  // أدوات التنسيق فوق شريط الكتابة
  Widget _composer() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FormatBar(format: _format, open: _formatOpen),
          _inputRow(),
        ],
      );

  Widget _inputRow() {
    // شريط الكتابة العائم فوق الخلفية (نفس شكل الدردشة الخاصة)
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF132544),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0x1FFFFFFF)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: ListenableBuilder(
                        listenable: _format,
                        builder: (context, _) => TextField(
                          controller: _controller,
                          textDirection: TextDirection.rtl,
                          onChanged: _onTyping,
                          minLines: 1,
                          maxLines: 5,
                          style: _format
                              .styleOn(const TextStyle(color: Colors.white)),
                          cursorColor: Colors.white,
                          decoration: const InputDecoration(
                            hintText: 'اكتب رسالة...',
                            hintStyle: TextStyle(color: Colors.white54),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 8, vertical: 14),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تنسيق النص',
                      color: _formatOpen
                          ? const Color(0xFF6CB8FF)
                          : Colors.white54,
                      icon: const Icon(Icons.text_format_rounded),
                      onPressed: () =>
                          setState(() => _formatOpen = !_formatOpen),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            _sendButton(),
          ],
        ),
      ),
    );
  }

  Widget _noticeBar({required String text, Widget? action}) {
    return SafeArea(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 8),
              action,
            ],
          ],
        ),
      ),
    );
  }

  // أسفل الشاشة: حقل الكتابة للأعضاء فقط
  Widget _bottomBar() {
    if (_deleted || _member == null || _banned == null) {
      return const SizedBox.shrink();
    }
    if (_banned!) {
      return _noticeBar(text: 'تم منعك من الانضمام إلى هذا الجروب');
    }
    if (_member!) {
      if (_chatBanned) {
        return _noticeBar(text: 'تم حظرك من الدردشة في الجروبات');
      }
      if (_muted) {
        final mins = ((_muteUntil - _nowMs) / 60000).ceil();
        final left = mins >= 1440
            ? '${(mins / 1440).ceil()} يوم'
            : mins >= 60
                ? '${(mins / 60).ceil()} ساعة'
                : '$mins دقيقة';
        return _noticeBar(text: 'أنت مكتوم في هذا الجروب، يتبقى تقريباً $left');
      }
      return _inputBar();
    }

    if (_isPrivate) return _privateRequestBar();

    return _noticeBar(
      text: 'انضم للجروب لتتمكن من رؤية الرسائل والمراسلة',
      action: _joining
          ? const CircularProgressIndicator()
          : FilledButton.icon(
              onPressed: _join,
              icon: const Icon(Icons.login),
              label: const Text('انضمام للجروب'),
            ),
    );
  }

  // للجروب الخاص: زر طلب الانضمام، أو إلغاء الطلب إذا كان معلقاً
  Widget _privateRequestBar() {
    return StreamBuilder<DatabaseEvent>(
      stream: _db.ref('join_requests/${widget.groupId}/$_myUid').onSaved,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final pending = snap.data!.snapshot.exists;
        if (pending) {
          return _noticeBar(
            text: 'طلبك قيد المراجعة، سيصلك الرد عند قبوله',
            action: TextButton(
              onPressed: () => cancelJoinRequest(widget.groupId),
              child: const Text('إلغاء الطلب'),
            ),
          );
        }
        return _noticeBar(
          text: 'هذا الجروب خاص، أرسل طلب انضمام ليقبله المشرف',
          action: _joining
              ? const CircularProgressIndicator()
              : FilledButton.icon(
                  onPressed: _join,
                  icon: const Icon(Icons.lock_person_rounded),
                  label: const Text('طلب انضمام'),
                ),
        );
      },
    );
  }

  Widget _locked() {
    if (_deleted) return const Center(child: Text('تم حذف هذا الجروب'));
    if (_member == null || _banned == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 56, color: Colors.grey),
          SizedBox(height: 12),
          Text('الرسائل للأعضاء فقط'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // زر الرجوع أثناء التحديد يلغي التحديد بدل الخروج من الشاشة
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _clearSel();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      appBar: _selecting ? _selectionBar() : AppBar(
        title: _title(),
        toolbarHeight: 68,
        backgroundColor: const Color(0xFF0C1B36),
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: 'بحث في الجروب',
            icon: const Icon(Icons.search_rounded),
            onPressed: _searchGroupMessages,
          ),
        ],
      ),
      body: ChatBackground(
        child: Column(
        children: [
          if (_canRead && _pins.isNotEmpty)
            PinnedMessageBar(
              pins: _pins,
              onTap: () => showPinnedSheet(
                context,
                pins: _pins,
                canUnpin: (p) => _canManage || p['sender'] == _myUid,
                onUnpin: _togglePin,
              ),
            ),
          Expanded(
            child: !_canRead
                ? _locked()
                : StreamBuilder<_GroupMessages>(
              stream: _messagesStream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('تعذر تحميل الرسائل: ${snap.error}'));
                }
                // قبل وصول بيانات الخادم نعرض النسخة المحفوظة إن وجدت
                if (!snap.hasData && _history.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                final byId = _history;
                var list = _historyList;

                // أضف رسائلي المعلّقة (قيد الإرسال أو الفاشلة) بعد الرسائل المحفوظة
                final serverIds = list.map((m) => m['id']).toSet();
                _outbox.removeWhere((o) => serverIds.contains(o['id']));
                if (_outbox.isNotEmpty) {
                  list = [
                    ...list,
                    for (final o in _outbox) Map<String, dynamic>.from(o),
                  ];
                }

                if (list.isEmpty) {
                  _visibleMessages = list;
                  return const Center(child: Text('لا توجد رسائل بعد'));
                }
                _visibleMessages = list;

                final indexById = <String, int>{
                  for (var i = 0; i < list.length; i++) list[i]['id'] as String: i,
                };

                return ListView.builder(
                  controller: _groupListCtl,
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  cacheExtent: 800,
                  addAutomaticKeepAlives: false,
                  // +1 لرسالة الترحيب في أعلى المحادثة عند الحاجة
                  itemCount: list.length + (_showWelcome && _groupInfo != null ? 1 : 0),
                  // مفتاح لكل رسالة: عند وصول رسالة جديدة تبقى العناصر القديمة كما هي
                  findChildIndexCallback: (key) {
                    if (key is ValueKey<String>) {
                      final j = indexById[key.value];
                      if (j != null) return list.length - 1 - j;
                    }
                    return null;
                  },
                  itemBuilder: (context, i) {
                    if (i == list.length) {
                      return GroupWelcomeBubble(
                        group: _groupInfo!,
                        onDismiss: _dismissWelcome,
                      );
                    }
                    final m = list[list.length - 1 - i];
                    return RecentFade(
                      key: ValueKey<String>(m['id'] as String),
                      timeMs: m['time'] is int ? m['time'] as int : null,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FlashHighlight(
                            key: _keyFor(m['id'] as String),
                            target: _flashId == m['id'],
                            trigger: _flashTick,
                            child: _messageItem(m, byId),
                          ),
                          if (m['pendingState'] == 'sending' ||
                              m['pendingState'] == 'failed')
                            OutboxStatusLine(
                              state: m['pendingState'] as String,
                              isMe: m['sender'] == _myUid,
                              onRetry: () => _retryGroup(m),
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          ValueListenableBuilder<List<String>>(
            valueListenable: _typingNotifier,
            builder: (_, __, ___) => _typingBubble(),
          ),
          _bottomBar(),
        ],
      ),
      ),
    );
  }
}
