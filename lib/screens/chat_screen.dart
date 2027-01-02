import '../chat_api/chat_drafts.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import '../chat_api/server_auth.dart' show chatApiBase;
import 'pm_chat.dart' show pmAuthHeaders, pmPoll;

import 'package:firebase_auth/firebase_auth.dart' hide UserInfo;
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import '../data/app_database.dart';
import 'package:flutter/services.dart';
import 'reply_widgets.dart';
import 'chat_sounds.dart';
import 'achievements.dart';
import 'reaction_sheet.dart';
import 'text_format.dart';
import 'recent_fade.dart';
import 'jump_to_bottom.dart';

import 'bans.dart';
import 'reports.dart';
import 'social_actions.dart';
import '../chat_api/chat_stream.dart';
import '../chat_api/typing_api.dart';
import '../chat_api/reactions_api.dart';
import '../chat_api/pins_api.dart';
import '../chat_api/blocks_api.dart';
import 'chat_server_sync.dart';
import 'verified_bubble.dart';
import 'premium_send_effect.dart';
import 'message_cleanup.dart';
import 'chat_background.dart';
import 'presence.dart';
import 'typing_indicator.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';
import 'stickers.dart';
import 'media_message.dart';
import 'message_pins.dart';
import 'saved_messages.dart';
import 'drafts.dart';
import 'chat_actions.dart';
import 'push.dart';
import 'quick_replies.dart';
import 'translation.dart';
import 'message_requests.dart';
import 'user_status.dart';
import 'contact_aliases.dart';
import 'message_flash.dart';
import 'streaks.dart';
import 'chat_ui.dart';

class ChatScreen extends StatefulWidget {
  final String otherUid;
  final String otherName;

  const ChatScreen({super.key, required this.otherUid, required this.otherName});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  late final String _myUid = FirebaseAuth.instance.currentUser!.uid;
  // معرّف ثابت للمحادثة بين الطرفين
  late final String _chatId = ([_myUid, widget.otherUid]..sort()).join('_');

  late final DatabaseReference _messagesRef =
      FirebaseDatabase.instance.ref('chats/$_chatId/messages');
  // حالة التواجد للطرف الآخر (مشغول/بعيد)
  late final Stream<UserStatus> _otherStatusStream =
      watchUserStatus(widget.otherUid);
  // الكتابة الجارية تمر عبر البث الفوري للخادم ولا تُخزَّن
  StreamSubscription<Map<String, dynamic>>? _typingSub;
  Timer? _otherTypingTimer;
  bool _otherTyping = false;

  // مدة بقاء الرسالة قبل حذفها تلقائياً
  static const Duration _messageLifetime = Duration(hours: 71);

  StreamSubscription<List<Map<String, dynamic>>>? _msgSub;
  StreamSubscription<String>? _sseSub;
  int _msgLimit = 100;
  bool _loadingOlder = false;
  bool _noMoreOlder = false;
  // وقت آخر مسح للسجل عندي (الرسائل الأقدم منه مخفية عندي فقط)
  int _clearedAt = 0;
  StreamSubscription<DatabaseEvent>? _clearedSub;
  StreamSubscription<DatabaseEvent>? _offsetSub;
  Timer? _typingTimer;
  Timer? _expiryTimer;
  List<Map<String, dynamic>> _messages = [];
  // الفرق بين ساعة الخادم وساعة الجهاز (لتفادي تأثير ضبط ساعة الجهاز)
  int _serverOffset = 0;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch + _serverOffset;

  bool _isExpired(Map<String, dynamic> m) {
    final t = m['time'];
    if (t is! int) return false;
    return false; // الرسائل دائمة
  }

  // نص الوقت المتبقي على حذف الرسالة
  String _remainingText(Map<String, dynamic> m) {
    final t = m['time'];
    if (t is! int) return '';
    // لا يتجاوز الباقي 71 ساعة حتى لو اختلفت الساعات قليلاً
    final elapsed = (_nowMs - t).clamp(0, _messageLifetime.inMilliseconds);
    final remaining = _messageLifetime.inMilliseconds - elapsed;
    if (remaining <= 0) return 'محفوظة على جهازك';
    final hours = (remaining / Duration.millisecondsPerHour).ceil();
    return '$hours س';
  }

  // حذف الرسائل المنتهية من قاعدة البيانات وإخفاؤها من الشاشة
  void _purgeExpired() {
    // تُحذف من الخادم فقط، وتبقى معروضة من نسخة الجهاز
    for (final m in _messages.where(_isExpired)) {
      final id = m['id'] as String;
      if (!_purgedIds.add(id)) continue;
      // قد تمنع قواعد الأمان حذف رسالة الطرف الآخر، لذلك نتجاهل الخطأ
      _serverDelete(id).catchError((_) {});
    }
  }

  final Set<String> _purgedIds = {};
  // عدد رسائل آخر دفعة من الخادم (لتحميل الأقدم)
  int _serverCount = 0;

  // حذف رسالة لم تعد على الخادم من هذا الجهاز
  Future<void> _deleteLocal(String id) async {
    await AppDatabase.instance.deleteMessage(_myUid, _chatId, id);
    _rawMessages = _rawMessages.where((m) => m['id'] != id).toList();
    await _render();
  }

  // دمج رسائل الجهاز القديمة مع رسائل الخادم، مرتبة بالوقت
  List<Map<String, dynamic>> _withArchive(List<Map<String, dynamic>> older,
      List<Map<String, dynamic>> list) {
    final ids = list.map((m) => m['id']).toSet();
    return [
      ...older.where((m) => _isExpired(m) && !ids.contains(m['id'])),
      ...list,
    ]..sort((a, b) =>
        ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));
  }

  // ---------- التشفير ----------
  List<Map<String, dynamic>> _rawMessages = [];
  int _renderId = 0;

  // الرد على رسالة
  Map<String, dynamic>? _replyTo;
  // الانتقال إلى الرسالة الأصلية من اقتباس الرد
  ScrollController? _listCtl;
  final Map<String, GlobalKey> _itemKeys = {};
  // رسائل في طور الإرسال أو فشلت: تظهر في القائمة مع حالتها
  final List<Map<String, dynamic>> _outbox = [];
  String? _flashId;
  int _flashTick = 0;
  bool _jumping = false;
  // الرسائل المثبتة في هذه الدردشة (الأحدث تثبيتاً أولاً)
  List<Map<String, dynamic>> _pins = [];
  StreamSubscription<Map<String, dynamic>>? _pinSub;
  bool _isPinned(String id) => _pins.any((p) => p['id'] == id);

  // الرسائل المحفوظة بنجمة (معرّفات فقط، لعرض النجمة وحالة الخيار)
  Set<String> _savedIds = {};
  StreamSubscription<DatabaseEvent>? _savedSub;

  Future<void> _toggleSave(Map<String, dynamic> m) async {
    final id = m['id'] as String;
    final err = await setSavedMessage(
      uid: _myUid,
      message: m,
      saved: !_savedIds.contains(id),
      isGroup: false,
      srcId: _chatId,
      srcName: widget.otherName,
    );
    if (err != null) _showMessage(err);
  }

  Future<void> _togglePin(Map<String, dynamic> m) async {
    final err = await setChatPin(
      widget.otherUid,
      m['id'] as String,
      !_isPinned(m['id'] as String),
    );
    if (err != null) _showMessage(err);
  }
  // من حظر من في هذه الدردشة
  StreamSubscription<Map<String, dynamic>>? _blockSub;
  Map<dynamic, dynamic> _chatBlocks = {};
  bool get _blockedByOther => _chatBlocks.keys.any((k) => k != _myUid);
  bool get _iBlockedThem => _chatBlocks.containsKey(_myUid);
  // حالة توثيق الطرفين: تُقرأ مرة واحدة للدردشة بدل فتح اتصال لكل رسالة
  bool _meVerified = false;
  bool _otherVerified = false;
  StreamSubscription<DatabaseEvent>? _meVerSub;
  StreamSubscription<DatabaseEvent>? _otherVerSub;
  // مظهر فقاعة كل طرف (null = لم يختر)
  String? _meStyle;
  String? _otherStyle;
  StreamSubscription<DatabaseEvent>? _meStyleSub;
  StreamSubscription<DatabaseEvent>? _otherStyleSub;
  // حظر الأدمن لي من المراسلة الخاصة (لا ينطبق على الأدمن)
  bool _dmBanned = false;
  StreamSubscription<UserBans>? _banSub;

  // فهرس بالمعرّف: بحث فوري عند عرض اقتباس الرد
  Map<String, Map<String, dynamic>> _byId = {};

  Map<String, dynamic>? _findById(String id) => _byId[id];

  // التفاعلات بالإيموجي: معرّف الرسالة ← {معرّف المستخدم: الإيموجي}
  Map<String, Map<String, String>> _reactions = {};
  StreamSubscription<Map<String, dynamic>>? _reactSub;

  Future<void> _toggleReaction(String msgId, String emoji) async {
    final target = _byId[msgId];
    if (target != null && _isExpired(target)) return;
    // الضغط على نفس الإيموجي مرة أخرى يلغي التفاعل
    final removing = _reactions[msgId]?[_myUid] == emoji;
    // الشاشة تتحدث من البث الفوري، فلا حاجة لتحديثها هنا
    final ok = await setChatReaction(widget.otherUid, msgId, removing ? null : emoji);
    if (!ok) _showMessage('تعذّر حفظ التفاعل');
  }

  // قائمة اختيار الإيموجي عند الضغطة الواحدة على الرسالة
  Future<void> _showReactPicker(Map<String, dynamic> m) async {
    if (_isExpired(m)) return;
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

  // عرض الرسائل
  Future<void> _render() async {
    final id = ++_renderId;
    final out = <Map<String, dynamic>>[];
    for (final raw in _rawMessages) {
      // الرسائل الأقدم من آخر مسح للسجل عندي مخفية
      final t = raw['time'];
      if (t is int && t <= _clearedAt) continue;
      final m = Map<String, dynamic>.from(raw);
      if (m['c'] != null) {
        // رسالة قديمة كانت مشفّرة ولا يمكن عرضها بعد إلغاء التشفير
        m['text'] = '🔒 رسالة قديمة مشفّرة';
        m['locked'] = true;
      }
      out.add(m);
    }
    if (!mounted || id != _renderId) return;
    // أضف رسائلي المعلّقة (التي لم تصل بعد أو فشلت) بعد الرسائل المحفوظة
    final serverIds = out.map((m) => m['id']).toSet();
    _outbox.removeWhere((o) => serverIds.contains(o['id']));
    for (final o in _outbox) {
      out.add(Map<String, dynamic>.from(o));
    }
    // أول رسالة غير مقروءة عند فتح المحادثة: تُحدَّد مرة واحدة قبل تعليمها مقروءة
    if (!_fromCache && !_unreadCaptured && out.isNotEmpty) {
      _unreadCaptured = true;
      for (final m in out) {
        if (m['sender'] != _myUid && m['seen'] != true) {
          _firstUnreadId = m['id'] as String;
          break;
        }
      }
    }
    setState(() {
      _messages = out;
      _byId = {for (final m in out) m['id'] as String: m};
    });
    // لا نعلّم الرسائل ولا نحذفها اعتماداً على النسخة المحلية
    if (!_fromCache) {
      _purgeExpired();
      _markSeen(_messages);
    }
  }

  @override
  void initState() {
    super.initState();
    _banSub = watchBans(_myUid).listen((b) {
      if (mounted) setState(() => _dmBanned = b.effective.dm);
    }, onError: (_) {});
    // حالة الحظر تُحمَّل من الخادم، وتُعاد قراءتها عند أي تغيير
    void loadBlockState() {
      fetchChatBlockState(widget.otherUid).then((s) {
        if (!mounted) return;
        setState(() => _chatBlocks = {
              if (s.iBlockedThem) _myUid: true,
              if (s.blockedByOther) widget.otherUid: true,
            });
      });
    }
    loadBlockState();
    _blockSub = ChatStream.blockEvents.listen((e) {
      if (e['chatId'] == _chatId) loadBlockState();
    });
    _meVerSub = FirebaseDatabase.instance
        .ref('users/$_myUid')
        .onSaved
        .listen((e) {
      if (mounted) setState(() => _meVerified = isAnyVerified(e.snapshot.value));
    }, onError: (_) {});
    _otherVerSub = FirebaseDatabase.instance
        .ref('users/${widget.otherUid}')
        .onSaved
        .listen((e) {
      if (mounted) setState(() => _otherVerified = isAnyVerified(e.snapshot.value));
    }, onError: (_) {});
    // مظهر فقاعة الطرفين
    _meStyleSub = FirebaseDatabase.instance
        .ref('user_bubble_style/$_myUid')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _meStyle = v is String ? v : null);
    }, onError: (_) {});
    _otherStyleSub = FirebaseDatabase.instance
        .ref('user_bubble_style/${widget.otherUid}')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _otherStyle = v is String ? v : null);
    }, onError: (_) {});
    _typingSub = ChatStream.typingEvents.listen((e) {
      if (!mounted) return;
      if (e['from'] != widget.otherUid || e['chatId'] != _chatId) return;
      final typing = e['typing'] == true;
      _otherTypingTimer?.cancel();
      setState(() => _otherTyping = typing);
      // إذا فُقد حدث "توقف" لأي سبب تنطفئ الحالة تلقائياً
      if (typing) {
        _otherTypingTimer = Timer(const Duration(seconds: 5), () {
          if (mounted) setState(() => _otherTyping = false);
        });
      }
    });

    _offsetSub = FirebaseDatabase.instance
        .ref('.info/serverTimeOffset')
        .onSaved
        .listen((event) {
      final v = event.snapshot.value;
      if (v is num) _serverOffset = v.toInt();
    });

    // تحديث عدّاد الوقت المتبقي وحذف المنتهي كل دقيقة
    _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _purgeExpired();
      if (mounted) setState(() {});
    });



    // التفاعلات بالإيموجي لكل رسائل المحادثة
    // التفاعلات تُحمَّل من الخادم عند الفتح، ثم تُحدَّث من البث الفوري
    fetchChatReactions(widget.otherUid).then((all) {
      if (mounted) setState(() => _reactions = all);
    });
    _reactSub = ChatStream.reactionEvents.listen((e) {
      if (!mounted || e['chatId'] != _chatId) return;
      final msgId = e['msgId'] as String?;
      final uid = e['uid'] as String?;
      if (msgId == null || uid == null) return;
      final emoji = e['emoji'] as String?;
      setState(() {
        final m = Map<String, String>.from(_reactions[msgId] ?? {});
        if (emoji == null) {
          m.remove(uid);
        } else {
          m[uid] = emoji;
        }
        _reactions = {..._reactions, msgId: m};
      });
    });

    // الرسائل المثبتة في الدردشة
    // استعادة المسودة المحفوظة لهذه المحادثة (مرة واحدة عند الفتح)
    _draftSub = FirebaseDatabase.instance
        .ref('drafts/$_myUid/$_chatId')
        .onSaved
        .listen((e) {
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
    // التثبيتات تُحمَّل من الخادم، وتُعاد قراءتها عند أي تغيير
    void loadPins() {
      fetchChatPins(widget.otherUid).then((list) {
        if (mounted) setState(() => _pins = list);
      });
    }
    loadPins();
    _pinSub = ChatStream.pinEvents.listen((e) {
      if (e['chatId'] == _chatId) loadPins();
    });


    _loadCachedMessages();
    _subscribeMessages();

    // فتح المحادثة يزيل علامة «غير مقروءة» التي وضعها المستخدم
    FirebaseDatabase.instance
        .ref('chat_marked_unread/$_myUid/$_chatId')
        .remove()
        .catchError((_) {});
    syncChatMarkToServer(_chatId, _myUid, false);

    _clearedSub = FirebaseDatabase.instance
        .ref('chat_cleared/$_myUid/$_chatId')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      _clearedAt = v is num ? v.toInt() : 0;
      _render();
    }, onError: (_) {});
  }

  void _subscribeMessages() {
    // عند وصول رسالة جديدة لهذه الدردشة يُسحب الجديد فوراً
    _sseSub = ChatStream.events.where((id) => id == _chatId).listen((_) {
      _fetchServerMessages().then(_applyServerRows).catchError((_) {});
    });
    _msgSub = pmPoll(_fetchServerMessages).listen(_applyServerRows);
  }

  void _applyServerRows(List<Map<String, dynamic>> rows) {
      _loadingOlder = false;
      final list = rows.map((m) => <String, dynamic>{
            'id': m['id'],
            'sender': m['sender'],
            'text': m['text'],
            'time': m['time'] is num ? (m['time'] as num).toInt() : 0,
            if (m['reply_to'] != null) 'replyTo': m['reply_to'],
            if (m['sticker'] == true) 'sticker': true,
            if (m['seen'] == true) 'seen': true,
            if (m['delivered'] == true) 'delivered': true,
          }).toList()
        ..sort((a, b) =>
            ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));

      _serverCount = list.length;
      _rawMessages = _withArchive(_rawMessages, list);
      _fromCache = false;
      _incomingSounds.check(list, _myUid);
      _render();
      _cacheMessages(list);
  }

  // هل المعروض حالياً من قاعدة البيانات المحلية؟
  bool _fromCache = false;

  Future<void> _cacheMessages(List<Map<String, dynamic>> list) async {
    try {
      // القائمة كاملة فقط إذا كنا متصلين وأقل من الحد المطلوب
      final complete = list.length < _msgLimit &&
          (await FirebaseDatabase.instance.ref('.info/connected').onSaved.first)
                  .snapshot
                  .value ==
              true;
      await AppDatabase.instance
          .saveMessages(_myUid, _chatId, list, complete: complete);
    } catch (_) {
      // فشل التخزين المحلي لا يوقف المحادثة
    }
  }

  Future<void> _loadCachedMessages() async {
    try {
      final cached =
          await AppDatabase.instance.messages(_myUid, _chatId);
      if (mounted && cached.isNotEmpty) {
        if (_rawMessages.isEmpty) {
          _rawMessages = cached;
          _fromCache = true;
        } else {
          // وصل الخادم أولاً: نضيف القديم المحفوظ فقط
          _rawMessages = _withArchive(cached, _rawMessages);
        }
        _render();
      }
    } catch (_) {}
  }

  // تحميل دفعة أقدم من الرسائل عند الوصول لأعلى المحادثة
  void _loadOlderMessages() {
    if (_loadingOlder || _noMoreOlder) return;
    if (_serverCount < _msgLimit) {
      _noMoreOlder = true;
      return;
    }
    _loadingOlder = true;
    _msgLimit += 100;
    _msgSub?.cancel();
    _sseSub?.cancel();
    _subscribeMessages();
  }

  void _onListScroll() {
    final p = _listCtl?.position;
    if (p == null || !p.hasPixels) return;
    // القائمة معكوسة: أعلى المحادثة هو أقصى مدى للتمرير
    if (p.pixels >= p.maxScrollExtent - 300) _loadOlderMessages();
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _sseSub?.cancel();
    _listCtl?.removeListener(_onListScroll);
    _clearedSub?.cancel();
    _reactSub?.cancel();
    _pinSub?.cancel();
    _savedSub?.cancel();
    // حفظ المسودة فوراً عند الخروج، لا بعد انتهاء المؤقت
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      saveDraft(_myUid, _chatId, _controller.text);
      saveServerChatDraft(_chatId, _controller.text);
    }
    _draftSub?.cancel();
    _blockSub?.cancel();
    _banSub?.cancel();
    _meVerSub?.cancel();
    _otherVerSub?.cancel();
    _meStyleSub?.cancel();
    _otherStyleSub?.cancel();
    _typingSub?.cancel();
    _offsetSub?.cancel();
    _typingTimer?.cancel();
    _expiryTimer?.cancel();
    sendTypingToServer(widget.otherUid, false);
    _otherTypingTimer?.cancel();
    _controller.dispose();
    _format.dispose();
    super.dispose();
  }

  // شريط أزرار فوق شريط الكتابة: الردود السريعة والملصقات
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

  // أول رسالة غير مقروءة عند فتح المحادثة
  String? _firstUnreadId;
  bool _unreadCaptured = false;

  // يحذف رسالة من الخادم (المرسل فقط)
  Future<void> _serverDelete(String id) async {
    final r = await http.delete(
      Uri.parse('$chatApiBase/api/chat/msg/$id'),
      headers: await pmAuthHeaders(),
    );
    if (r.statusCode != 200) throw Exception('delete failed ${r.statusCode}');
  }

  // يجلب آخر الرسائل من الخادم (جلب دوري من pmPoll)
  Future<List<Map<String, dynamic>>> _fetchServerMessages() async {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/${widget.otherUid}/messages?limit=$_msgLimit'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) {
      throw Exception('load failed ${res.statusCode}');
    }
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  // يرسل حالة الاستلام والقراءة إلى الخادم، ويتجاهل الخطأ لأنها تُعاد لاحقاً
  Future<void> _patchReceipt(String id) async {
    try {
      await http.patch(
        Uri.parse('$chatApiBase/api/chat/msg/$id'),
        headers: await pmAuthHeaders(),
        body: jsonEncode({'delivered': true, 'seen': true}),
      );
    } catch (_) {}
  }

  // تعليم رسائل الطرف الآخر كمستلمة ومقروءة
  void _markSeen(List<Map<String, dynamic>> list) {
    for (final m in list) {
      // المحفوظة فقط على الجهاز لا نكتب عليها في الخادم
      if (_isExpired(m)) continue;
      if (m['sender'] != _myUid && (m['delivered'] != true || m['seen'] != true)) {
        _patchReceipt(m['id'] as String);
      }
    }
  }

  // علامة حالة رسالتي: جارٍ الإرسال، فشل (مع إعادة المحاولة)، ✓ مُرسلة، ✓✓ مُستلمة، ✓✓ زرقاء مقروءة
  // شكل الجروب: صورة الطرف الآخر بجانب فقاعته، ورسائلي بدون صورة
  Widget _chatRow(bool isMe, Widget Function(UserInfo? u) build) {
    if (isMe) {
      return Align(alignment: Alignment.centerLeft, child: build(null));
    }
    return UserLive(
      uid: widget.otherUid,
      builder: (context, u) => Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            UserAvatar(user: u, radius: 16),
            const SizedBox(width: 6),
            Flexible(child: build(u)),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }

  // اسم المرسل داخل الفقاعة (يفتح ملفه الشخصي)
  Widget _senderHeader(UserInfo u) {
    return GestureDetector(
      onTap: () => openUserProfile(context, widget.otherUid),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: ValueListenableBuilder<Map<String, String>>(
          valueListenable: ContactAliases.map,
          builder: (_, __, ___) => NameWithBadge(
            name: ContactAliases.displayName(widget.otherUid, u.shownName),
            verified: u.verified, goldVerified: u.goldVerified,
            tier: u.tier,
            badgeHidden: u.badgeHidden,
            badgeSize: 13,
            nameColor: u.nameTint,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: (u.verified || u.goldVerified) && u.bubbleStyle == 'royal'
                  ? Colors.white
                  : const Color(0xFF111111),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tick(Map<String, dynamic> m) {
    final pending = m['pendingState'];
    if (pending == 'sending') {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 12, color: Colors.grey),
          SizedBox(width: 3),
          Text('جارٍ الإرسال',
              style: TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      );
    }
    if (pending == 'failed') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 14, color: Colors.redAccent),
          const SizedBox(width: 3),
          const Text('تعذر الإرسال',
              style: TextStyle(fontSize: 10, color: Colors.redAccent)),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _retry(m),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.refresh_rounded, size: 16, color: Colors.redAccent),
                  SizedBox(width: 2),
                  Text('إعادة المحاولة',
                      style: TextStyle(
                          fontSize: 10,
                          color: Colors.redAccent,
                          decoration: TextDecoration.underline)),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (m['seen'] == true) {
      return const Icon(Icons.done_all, size: 14, color: Colors.lightBlueAccent);
    }
    if (m['delivered'] == true) {
      return const Icon(Icons.done_all, size: 14, color: Colors.grey);
    }
    return const Icon(Icons.check, size: 14, color: Colors.grey);
  }

  bool _typingSent = false;
  DateTime _lastTypingSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  final IncomingSoundTracker _incomingSounds = IncomingSoundTracker();

  // ---------- المسودات ----------
  Timer? _draftTimer;
  StreamSubscription<DatabaseEvent>? _draftSub;
  bool _draftRestored = false;

  // يحفظ المسودة بعد توقف الكتابة 800 ملّي ثانية (لتقليل الكتابة على الخادم)
  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      saveDraft(_myUid, _chatId, _controller.text);
      saveServerChatDraft(_chatId, _controller.text);
    });
  }

  // شريط أزرار التنسيق مفتوح
  bool _formatOpen = false;

  // التنسيق المختار للرسالة القادمة (بلا رموز في حقل الكتابة)
  final ComposerFormat _format = ComposerFormat();

  void _onTyping(String _) {
    _scheduleDraft();
    // الكتابة تُرسل مرة واحدة فقط، لا عند كل حرف
    // نرسل "يكتب" ثم نجدده كل ثانيتين تقريباً ما دام المستخدم يكتب
    final now = DateTime.now();
    if (!_typingSent || now.difference(_lastTypingSentAt) > const Duration(seconds: 2)) {
      _typingSent = true;
      _lastTypingSentAt = now;
      sendTypingToServer(widget.otherUid, true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _typingSent = false;
      sendTypingToServer(widget.otherUid, false);
    });
  }

  Future<void> _send({String? sticker, String? media}) async {
    final text = media ??
        (sticker != null
            ? stickerMarker(sticker)
            : _format.wrap(_controller.text.trim()));
    if (text.isEmpty) return;
    if (_dmBanned) {
      _showMessage('تم حظرك من المراسلة الخاصة');
      return;
    }
    if (_blockedByOther) {
      _showMessage('لا يمكنك مراسلة هذا المستخدم');
      return;
    }
    final reply = _replyTo;
    if (sticker == null && media == null) {
      _controller.clear();
      // التنسيق المختار يخص هذه الرسالة فقط
      _format.clear();
      // أُرسلت الرسالة، فالمسودة لم تعد لازمة
      _draftTimer?.cancel();
      saveDraft(_myUid, _chatId, '');
      saveServerChatDraft(_chatId, '');
    }
    setState(() => _replyTo = null);

    _typingTimer?.cancel();
    _typingSent = false;
    sendTypingToServer(widget.otherUid, false);

    final localId = _messagesRef.push().key!;
    final item = <String, dynamic>{
      'id': localId,
      'sender': _myUid,
      'text': text,
      if (reply != null) 'replyTo': reply['id'],
      'time': DateTime.now().millisecondsSinceEpoch,
      'pendingState': 'sending',
      // الوسائط مثل الملصق: لا تُعاد إلى حقل الكتابة
      if (sticker != null || media != null) 'sticker': true,
    };
    // تظهر الرسالة فوراً بحالة "جارٍ الإرسال" ثم تتحدث حالتها
    _outbox.add(item);
    ChatSounds.sent();
    _render();
    await _deliver(item);
  }

  // يرسل رسالة من قائمة الانتظار. عند إعادة المحاولة نستخدم المفتاح نفسه، فلا تتكرر الرسالة
  Future<void> _deliver(Map<String, dynamic> item) async {
    final id = item['id'] as String;
    final text = item['text'] as String;
    final isSticker = item['sticker'] == true;
    try {
      // المستلم لا يتابعني: الإرسال مسموح بحد رسالة واحدة حتى يقبل الطلب
      if (item['counted'] != true &&
          await needsMessageRequest(widget.otherUid, _chatId)) {
        final blocked = await requestSendBlockReason(widget.otherUid, _chatId);
        if (blocked != null) {
          _outbox.removeWhere((o) => o['id'] == id);
          if (mounted && !isSticker && _controller.text.isEmpty) {
            _controller.text = stripFormatting(text);
          }
          _render();
          _showMessage(blocked);
          return;
        }
        await registerRequestSend(widget.otherUid, _chatId);
        item['counted'] = true;
      }
      final sendRes = await http
          .post(
            Uri.parse('$chatApiBase/api/chat/${widget.otherUid}/messages'),
            headers: await pmAuthHeaders(),
            body: jsonEncode({
              'id': id,
              'text': text,
              if (item['replyTo'] != null) 'replyTo': item['replyTo'],
              if (isSticker) 'sticker': true,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (sendRes.statusCode == 403) {
        // الحظر في أحد الاتجاهين: تُزال الرسالة ولا تُعاد المحاولة
        _outbox.removeWhere((o) => o['id'] == id);
        _render();
        _showMessage('لا يمكنك مراسلة هذا المستخدم');
        return;
      }
      if (sendRes.statusCode != 201 && sendRes.statusCode != 200) {
        throw Exception('send failed ${sendRes.statusCode}');
      }
    } catch (_) {
      // فشل الإرسال أو انتهت المهلة (انقطاع الاتصال): تبقى الرسالة بحالة فشل لإعادة المحاولة
      item['pendingState'] = 'failed';
      _render();
      return;
    }
    item['pendingState'] = 'sent';
    _render();
    unlockAchievement('first_message');
    // الستريك: نسجّل أن هذا الطرف أرسل اليوم (بلا انتظار ولا تعطيل للإرسال)
    recordStreakMessage(
      chatId: _chatId,
      myUid: _myUid,
    );

    try {
      // تسجيل المحادثة في قائمة محادثات الطرفين
      await FirebaseDatabase.instance.ref().update({
        'user_chats/$_myUid/$_chatId': {
          'with': widget.otherUid,
          'updatedAt': ServerValue.timestamp,
        },
        'user_chats/${widget.otherUid}/$_chatId': {
          'with': _myUid,
          'updatedAt': ServerValue.timestamp,
        },
      });
      // الإشعار بعد تسجيل قائمة المحادثات، لأن الخادم يحتاجها لمعرفة المستلم
      Push.notifyPrivate(_chatId, id);
      // إن كان الطرف الآخر مشغولاً أو بعيداً مع رد تلقائي: نعرضه للمرسل بعد الإرسال
      if (!isSticker) {
        final st = await fetchUserStatus(widget.otherUid);
        if (st.active && st.autoReply.isNotEmpty && mounted) {
          _showMessage('الرد التلقائي: ${st.autoReply}');
        }
      }
    } catch (_) {}
  }

  // إعادة إرسال رسالة فشلت دون إعادة كتابتها
  Future<void> _retry(Map<String, dynamic> item) async {
    // نعمل على النسخة الأصلية في قائمة الانتظار لا على نسخة العرض
    final i = _outbox.indexWhere((o) => o['id'] == item['id']);
    if (i < 0) return;
    final live = _outbox[i];
    live['pendingState'] = 'sending';
    _render();
    await _deliver(live);
  }

  // مفتاح عنصر الرسالة للوصول إليه عند الانتقال
  GlobalKey _keyFor(String id) => _itemKeys.putIfAbsent(id, () => GlobalKey());

  ScrollController _attachCtl(ScrollController c) {
    if (_listCtl != c) {
      _listCtl?.removeListener(_onListScroll);
      c.addListener(_onListScroll);
    }
    _listCtl = c;
    return c;
  }

  // ينتقل إلى الرسالة الأصلية ثم يبرزها بوميض لطيف
  Future<void> _jumpToMessage(String id) async {
    if (_jumping) return;
    final idx = _messages.lastIndexWhere((m) => m['id'] == id);
    final ctl = _listCtl;
    if (idx < 0 || ctl == null || !ctl.hasClients) {
      _showMessage('الرسالة الأصلية غير متوفرة');
      return;
    }
    _jumping = true;
    try {
      // القائمة معكوسة: الرسالة بترتيب عرضها من الأسفل
      final displayIndex = _messages.length - 1 - idx;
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
        final avg = maxExtent / math.max(1, _messages.length);
        ctl.jumpTo((displayIndex * avg).clamp(0.0, maxExtent));
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted) return;
      setState(() {
        _flashId = id;
        _flashTick++;
      });
      // بعد انتهاء الوميض نُنهي التبرير حتى لا يتكرر عند إعادة بناء العنصر
      Future.delayed(const Duration(milliseconds: 1300), () {
        if (mounted && _flashId == id) setState(() => _flashId = null);
      });
    } finally {
      _jumping = false;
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
    if (_dmBanned || _blockedByOther) {
      _showMessage('لا يمكنك مراسلة هذا المستخدم');
      return;
    }
    final media = await pickMediaMessage(context);
    if (media == null || !mounted) return;
    await _send(media: media);
  }

  // قائمة منبثقة وسط الشاشة: نسخ، إبلاغ (للآخرين)، تعديل وحذف (لرسائلي)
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

  void _showMessageOptions(Map<String, dynamic> m) {
    final isMe = m['sender'] == _myUid;
    // الوسائط تُعامل كالملصق: بلا نسخ أو ترجمة أو تعديل
    final isSticker = stickerFileOf(m['text'] ?? '') != null ||
        isMediaText('${m['text'] ?? ''}');
    final locked = m['locked'] == true;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.only(
            bottom: 8 + MediaQuery.of(ctx).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
          if (!isSticker)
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
          if (!isSticker && !locked && '${m['text'] ?? ''}'.trim().isNotEmpty)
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
          if (!locked)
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
          if (!isMe && !locked)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                reportMessage(context,
                    message: m, chatId: _chatId, isGroup: false);
              },
              child: const Row(children: [
                Icon(Icons.flag_outlined),
                SizedBox(width: 12),
                Text('إبلاغ'),
              ]),
            ),
          if (isMe && !locked && !isSticker && !_isExpired(m))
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
          if (!locked && !isSticker)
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
          if (!locked && !isSticker && !_isExpired(m))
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
          if (isMe || _isExpired(m))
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
      ),
    );
  }

  // بحث داخل الرسائل المحمّلة في هذه الدردشة
  Future<void> _searchMessages() async {
    final controller = TextEditingController();
    String query = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final q = query.trim().toLowerCase();
          final results = q.isEmpty
              ? <Map<String, dynamic>>[]
              : _messages
                  .where((m) =>
                      stickerFileOf(m['text'] ?? '') == null &&
                      !isMediaText('${m['text'] ?? ''}') &&
                      m['locked'] != true &&
                      '${m['text'] ?? ''}'.toLowerCase().contains(q))
                  .toList()
                  .reversed
                  .toList();
          return AlertDialog(
            title: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'ابحث في الرسائل'),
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
    final editController = TextEditingController(text: (m['text'] ?? '') as String);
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
    editController.dispose();

    if (newText == null || newText.isEmpty || newText == m['text']) return;
    try {
      final editRes = await http.patch(
        Uri.parse('$chatApiBase/api/chat/msg/${m['id']}/text'),
        headers: await pmAuthHeaders(),
        body: jsonEncode({'text': newText}),
      );
      if (editRes.statusCode != 200) {
        throw Exception('edit failed ${editRes.statusCode}');
      }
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
    if (_isExpired(m)) {
      await _deleteLocal(m['id'] as String);
      return;
    }
    try {
      await _serverDelete(m['id'] as String);
    } catch (e) {
      _showMessage('تعذر حذف الرسالة: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------- تحديد عدة رسائل ----------
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

  void _toggleSel(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _clearSel() => setState(() => _selected.clear());

  // الرسائل المحددة مرتبة بوقت الإرسال
  List<Map<String, dynamic>> _selectedMsgs() {
    final list = _messages.where((m) => _selected.contains(m['id'])).toList();
    list.sort((a, b) =>
        ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));
    return list;
  }

  // رسالة نصية يمكن نسخها أو توجيهها أو حفظها (لا ملصقات ولا مشفّرة)
  bool _isTextMsg(Map<String, dynamic> m) =>
      stickerFileOf('${m['text'] ?? ''}') == null &&
      !isMediaText('${m['text'] ?? ''}') &&
      m['locked'] != true;

  PreferredSizeWidget _selectionBar() {
    final msgs = _selectedMsgs();
    final canDelete = msgs.any((m) => m['sender'] == _myUid);
    return AppBar(
      backgroundColor: const Color(0xFF1B3A6B),
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        tooltip: 'إلغاء التحديد',
        icon: const Icon(Icons.close_rounded),
        onPressed: _clearSel,
      ),
      title: Text('${_selected.length} محددة'),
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
            tooltip: 'حذف رسائلي المحددة',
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
    var failed = 0;
    String? firstErr;
    for (final m in msgs) {
      final err = await setSavedMessage(
        uid: _myUid,
        message: m,
        saved: true,
        isGroup: false,
        srcId: _chatId,
        srcName: widget.otherName,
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
    // في الدردشة الخاصة لا يُحذف إلا ما أرسلته أنا
    final mine = _selectedMsgs()
        .where((m) => m['sender'] == _myUid || _isExpired(m))
        .toList();
    if (mine.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف ${mine.length} رسالة'),
        content: const Text(
            'هل تريد حذف الرسائل المحددة؟ رسائل الطرف الآخر لا تُحذف.'),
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
      if (_isExpired(m)) return _deleteLocal(id);
      await _serverDelete(id).catchError((_) {});
    }));
    _clearSel();
  }

  // شريط الرد فوق حقل الكتابة
  Widget _replyBar() {
    final r = _replyTo;
    if (r == null) return const SizedBox.shrink();
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: ReplyQuote(
              target: r,
              nameOf: (s) => s == _myUid ? 'أنت' : widget.otherName,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  // تنبيه الحظر في الأعلى من جهتي أو جهة الطرف الآخر
  Widget _blockBar() {
    if (_dmBanned) {
      return Container(
        width: double.infinity,
        color: Colors.red.shade100,
        padding: const EdgeInsets.all(8),
        child: const Text(
          'تم حظرك من المراسلة الخاصة',
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(color: Colors.black87),
        ),
      );
    }
    if (!_blockedByOther && !_iBlockedThem) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: Colors.orange.shade100,
      padding: const EdgeInsets.all(8),
      child: _iBlockedThem
          ? Column(
              children: [
                const Text('حظرت هذا المستخدم',
                    textDirection: TextDirection.rtl),
                TextButton(
                  onPressed: () => setBlocked(widget.otherUid, false),
                  child: const Text('إلغاء الحظر'),
                ),
              ],
            )
          : const Text(
              'لا يمكن مراسلة هذا المستخدم',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(color: Colors.black87),
            ),
    );
  }

  // السطر تحت اليوزر: أنيميشن الكتابة أو حالة الاتصال
  Widget _statusLine() {
    return SizedBox(
      height: 18,
      child: PresenceLive(
        uid: widget.otherUid,
        builder: (context, pres) => StreamBuilder<UserStatus>(
          stream: _otherStatusStream,
          builder: (context, snap) {
            final st = snap.data;
            final busy = st != null && st.active;
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _otherTyping
                  ? const Padding(
                      key: ValueKey('typing'),
                      padding: EdgeInsets.only(top: 6),
                      child: TypingDots(color: Colors.white, size: 6),
                    )
                  : Text(
                      busy ? st.label : presenceText(pres),
                      key: const ValueKey('presence'),
                      style: TextStyle(
                        fontSize: 12,
                        color: busy
                            ? Colors.amberAccent
                            : (isOnline(pres)
                                ? Colors.greenAccent
                                : Colors.white70),
                      ),
                    ),
            );
          },
        ),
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
    final shownName =
        widget.otherName.trim().isEmpty ? 'مستخدم بدون اسم' : widget.otherName;

    return Scaffold(
      appBar: _selecting ? _selectionBar() : AppBar(
        toolbarHeight: 68,
        titleSpacing: 0,
        backgroundColor: const Color(0xFF0C1B36),
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF15305C), Color(0xFF0C1B36)],
            ),
          ),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
        ),
        actions: [
          IconButton(
            tooltip: 'بحث في الرسائل',
            icon: const Icon(Icons.search_rounded),
            onPressed: _searchMessages,
          ),
          IconButton(
            tooltip: 'إجراءات المحادثة',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => showChatActionsSheet(
              context,
              chatId: _chatId,
              otherUid: widget.otherUid,
            ),
          ),
        ],
        // الضغط على الاسم يفتح الملف الشخصي
        title: InkWell(
          onTap: () => openUserProfile(context, widget.otherUid, fromChat: true),
          child: UserLive(
            uid: widget.otherUid,
            builder: (context, u) => Row(
              children: [
                UserAvatar(user: u, radius: 18, openProfileOnTap: false),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ValueListenableBuilder<Map<String, String>>(
                        valueListenable: ContactAliases.map,
                        builder: (_, __, ___) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: NameWithBadge(
                                name: ContactAliases.displayName(widget.otherUid,
                                    u.name.isEmpty ? shownName : u.name),
                                nameColor: u.nameTint,
                                verified: u.verified, goldVerified: u.goldVerified,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                            const SizedBox(width: 4),
                            StreakBadge(
                              chatId: _chatId,
                              myUid: _myUid,
                              otherUid: widget.otherUid,
                            ),
                          ],
                        ),
                      ),
                      _statusLine(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: ChatBackground(
        child: Column(
        children: [
          if (_pins.isNotEmpty)
            PinnedMessageBar(
              pins: _pins,
              onTap: () => showPinnedSheet(
                context,
                pins: _pins,
                canUnpin: (_) => true,
                onUnpin: _togglePin,
              ),
            ),
          Expanded(
            child: MessagesPanel(
            child: JumpToBottom(
            messages: _messages,
            myUid: _myUid,
            builder: (scrollCtl) => ListView.builder(
              controller: _attachCtl(scrollCtl),
              reverse: true,
              padding: const EdgeInsets.all(12),
              cacheExtent: 800,
              addAutomaticKeepAlives: false,
              itemCount: _messages.length,
              // مفتاح لكل رسالة: عند وصول رسالة جديدة تبقى العناصر القديمة كما هي
              findChildIndexCallback: (key) {
                if (key is ValueKey<String>) {
                  final j = _messages.lastIndexWhere((m) => m['id'] == key.value);
                  if (j >= 0) return _messages.length - 1 - j;
                }
                return null;
              },
              itemBuilder: (context, i) {
                final m = _messages[_messages.length - 1 - i];
                final isMe = m['sender'] == _myUid;

                return RecentFade(
                  key: ValueKey<String>(m['id'] as String),
                  timeMs: m['time'] is int ? m['time'] as int : null,
                  child: DayHeader(
                  timeMs: m['time'],
                  previousMs: i < _messages.length - 1
                      ? _messages[_messages.length - 2 - i]['time']
                      : null,
                  nowMs: _nowMs,
                  child: WithUnreadDivider(
                  show: m['id'] == _firstUnreadId,
                  child: _chatRow(isMe, (u) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FlashHighlight(
                        key: _keyFor(m['id'] as String),
                        target: _flashId == m['id'],
                        trigger: _flashTick,
                        child: SwipeToReply(
                        isMe: isMe,
                        enabled: !_selecting &&
                            stickerFileOf(m['text'] ?? '') == null &&
                            !hasSpoiler('${m['text'] ?? ''}'),
                        onReply: () => setState(() => _replyTo = m),
                        child: GestureDetector(
                        onTap: () => _selecting ? _toggleSel(m['id'] as String) : _showReactPicker(m),
                        onLongPress: () => _showMessageOptions(m),
                        child: stickerFileOf(m['text'] ?? '') != null
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  messageBody(m['text'] ?? ''),
                                  if (isMe)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: _tick(m),
                                    ),
                                ],
                              )
                            : ChatBubbleFrame(
                          verified: isMe ? _meVerified : _otherVerified,
                          styleId: isMe ? _meStyle : _otherStyle,
                                                    fresh: isFreshMessage(m['time'], _nowMs),
                          isMe: isMe,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isMe && u != null) _senderHeader(u),
                              if (m['replyTo'] is String)
                                ReplyQuote(
                                  target: _findById(m['replyTo'] as String),
                                  nameOf: (s) =>
                                      s == _myUid ? 'أنت' : widget.otherName,
                                  onTap: () => _jumpToMessage(m['replyTo'] as String),
                                ),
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
                                  style: TextStyle(
                                      fontSize: 10, color: Colors.grey),
                                ),
                              if (isMe)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: _tick(m),
                                ),
                            ],
                          ),
                        ),
                        ),
                      ),
                      ),
                      _reactionRow(m['id'] as String),
                      // الوقت المتبقي على حذف الرسالة (خارج الفقاعة)
                      Padding(
                        padding: const EdgeInsets.only(
                            top: 4, bottom: 8, left: 8, right: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              MessageCleanup.sentTime(m['time'], _nowMs),
                              style: const TextStyle(
                                  fontSize: 10.5, color: Color(0xFF5B6B85)),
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
                            const Icon(Icons.timer_outlined,
                                size: 11, color: Colors.grey),
                            const SizedBox(width: 3),
                            Text(
                              _remainingText(m),
                              style: const TextStyle(
                                  fontSize: 10, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )),
                  ),
                  ),
                );
              },
            ),
            ),
            ),
          ),
          _blockBar(),
          _replyBar(),
          ModernTypingBubble(visible: _otherTyping),
          FormatBar(format: _format, open: _formatOpen),
          // شريط الكتابة العائم فوق الخلفية
          SafeArea(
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
                          IconButton(
                            tooltip: 'ملصقات',
                            color: Colors.white60,
                            icon: const Icon(Icons.emoji_emotions_outlined),
                            onPressed: _pickAndSend,
                          ),
                          IconButton(
                            tooltip: 'إرفاق',
                            color: Colors.white60,
                            icon: const Icon(Icons.attach_file_rounded),
                            onPressed: _attachMedia,
                          ),
                          Expanded(
                            child: ListenableBuilder(
                              listenable: _format,
                              builder: (context, _) => TextField(
                                controller: _controller,
                                textDirection: TextDirection.rtl,
                                onChanged: _onTyping,
                                minLines: 1,
                                maxLines: 5,
                                style: _format.styleOn(
                                    const TextStyle(color: Colors.white)),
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
                          QuickRepliesButton(onPressed: _openQuickReplies),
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
                  SendButton(
                    controller: _controller,
                    onPressed: () => _send(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
