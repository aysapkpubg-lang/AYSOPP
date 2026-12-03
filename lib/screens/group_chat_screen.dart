import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'push.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'package:flutter/services.dart';
import 'bans.dart';

import 'group_info_screen.dart';
import 'groups.dart';
import 'reply_widgets.dart';
import 'recent_fade.dart';
import 'social_actions.dart';
import 'reports.dart';
import 'unread.dart';
import 'verified_bubble.dart';
import 'message_cleanup.dart';
import 'chat_background.dart';
import 'mention_text.dart';
import 'typing_indicator.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';
import 'stickers.dart';
import 'message_pins.dart';
import 'saved_messages.dart';
import 'drafts.dart';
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

  late final DatabaseReference _messagesRef =
      _db.ref('group_messages/${widget.groupId}');
  late final DatabaseReference _myTypingRef =
      _db.ref('group_typing/${widget.groupId}/$_myUid');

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
  int _serverOffset = 0;
  int get _nowMs => DateTime.now().millisecondsSinceEpoch + _serverOffset;

  late final Stream<DatabaseEvent> _groupStream =
      _db.ref('groups/${widget.groupId}').onValue;
  DatabaseEvent? _lastGroupEvent;
  late final Stream<DatabaseEvent> _membersStream =
      _db.ref('group_members/${widget.groupId}').onValue;

  StreamSubscription<DatabaseEvent>? _typingSub;
  List<String> _typingUids = [];
  Timer? _typingTimer;
  bool _disconnectSet = false;
  bool _joining = false;
  bool _isPrivate = false;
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
  StreamSubscription<DatabaseEvent>? _pinSub;
  DatabaseReference get _pinsRef => _db.ref('group_pins/${widget.groupId}');
  bool _isPinned(String id) => _pins.any((p) => p['id'] == id);

  // ---------- الوضع البطيء ----------
  // المالك والمشرفون مستثنون من الفاصل (مثل القواعد في قاعدة البيانات)
  bool get _slowApplies => _slowSeconds > 0 && !_canManage;

  void startSlowMode() {
    _slowSub = _db.ref('group_slow/${widget.groupId}').onValue.listen((e) {
      final v = e.snapshot.value;
      if (!mounted) return;
      setState(() => _slowSeconds = v is num ? v.toInt() : 0);
      _recomputeCooldown();
    }, onError: (_) {});
    _lastSub =
        _db.ref('group_last_msg/${widget.groupId}/$_myUid').onValue.listen((e) {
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
    final err = await setMessagePin(
      pinsRef: _pinsRef,
      uid: _myUid,
      message: m,
      pin: !_isPinned(m['id'] as String),
    );
    if (err != null) _showMessage(err);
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
  static const List<String> _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  Map<String, Map<String, String>> _reactions = {};
  StreamSubscription<DatabaseEvent>? _reactSub;

  Future<void> _toggleReaction(String msgId, String emoji) async {
    final ref = _db.ref('group_reactions/${widget.groupId}/$msgId/$_myUid');
    try {
      // الضغط على نفس الإيموجي مرة أخرى يلغي التفاعل
      if (_reactions[msgId]?[_myUid] == emoji) {
        await ref.remove();
      } else {
        await ref.set(emoji);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر حفظ التفاعل')));
      }
    }
  }

  // قائمة اختيار الإيموجي عند الضغطة الواحدة على الرسالة
  void _showReactPicker(Map<String, dynamic> m) {
    final id = m['id'] as String;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _reactionEmojis)
                InkWell(
                  borderRadius: BorderRadius.circular(30),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleReaction(id, e);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(e, style: const TextStyle(fontSize: 28)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _muteUntil = v is num ? v.toInt() : 0);
    }, onError: (_) {});
    _meVerSub = _db.ref('users/$_myUid/isVerified').onValue.listen((e) {
      if (mounted) setState(() => _meVerified = e.snapshot.value == true);
    }, onError: (_) {});
    _meStyleSub = _db.ref('user_bubble_style/$_myUid').onValue.listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _meStyle = v is String ? v : null);
    }, onError: (_) {});
    _ownerSub = _db.ref('groups/${widget.groupId}').onValue.listen((e) {
      _deleted = !e.snapshot.exists;
      final info = GroupInfo.fromValue(widget.groupId, e.snapshot.value);
      _ownerUid = info.ownerUid;
      _isPrivate = info.isPrivate;
      _updateAccess();
    }, onError: (_) {});
    // استعادة مسودة الجروب (مرة واحدة عند الفتح)
    _draftSub = _db.ref('drafts/$_myUid/${widget.groupId}').onValue.listen((e) {
      if (_draftRestored) return;
      _draftRestored = true;
      final v = e.snapshot.value;
      if (v is Map && v['text'] is String && _controller.text.isEmpty) {
        _controller.text = v['text'] as String;
        _controller.selection =
            TextSelection.collapsed(offset: _controller.text.length);
      }
    }, onError: (_) {});
    _savedSub = savedRefFor(_myUid).onValue.listen((e) {
      final v = e.snapshot.value;
      final ids = v is Map ? v.keys.map((k) => k.toString()).toSet() : <String>{};
      if (mounted) setState(() => _savedIds = ids);
    }, onError: (_) {});
    _pinSub = _pinsRef.onValue.listen((e) {
      if (mounted) setState(() => _pins = activePins(e.snapshot.value));
    }, onError: (_) {});
    _reactSub = _db.ref('group_reactions/${widget.groupId}').onValue.listen((e) {
      final v = e.snapshot.value;
      final out = <String, Map<String, String>>{};
      if (v is Map) {
        v.forEach((msgId, users) {
          if (users is Map) {
            out[msgId.toString()] = {
              for (final u in users.entries) u.key.toString(): u.value.toString(),
            };
          }
        });
      }
      if (mounted) setState(() => _reactions = out);
    }, onError: (_) {});
    startSlowMode();
    _offsetSub = _db.ref('.info/serverTimeOffset').onValue.listen((e) {
      final v = e.snapshot.value;
      if (v is num && mounted) setState(() => _serverOffset = v.toInt());
    });
    // تحديث العدّاد وحذف المنتهي كل دقيقة
    _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_canRead) MessageCleanup.purgeGroup(widget.groupId);
      if (mounted) setState(() {});
    });
    _memberSub = _db
        .ref('group_members/${widget.groupId}/$_myUid')
        .onValue
        .listen((e) {
      _member = e.snapshot.exists;
      final mv = e.snapshot.value;
      _myRole = mv is Map ? '${mv['role'] ?? 'member'}' : 'member';
      _updateAccess();
    }, onError: (_) {
      _member = false;
      _myRole = 'member';
      _updateAccess();
    });
    _bannedSub = _db
        .ref('group_banned/${widget.groupId}/$_myUid')
        .onValue
        .listen((e) {
      _banned = e.snapshot.exists;
      _updateAccess();
    }, onError: (_) {
      _banned = false;
      _updateAccess();
    });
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
      final q = _messagesRef.orderByChild('time').limitToLast(100);
      q.keepSynced(true); // حفظ رسائل الجروب محلياً
      _messagesStream = q.onValue.map((e) {
        final parsed = _parseMessages(e);
        _markReadIfNew(parsed);
        return parsed;
      });
      _listenTyping();
      MessageCleanup.purgeGroup(widget.groupId);
      Unread.markGroupRead(widget.groupId);
    } else if (!_canRead && _messagesStream != null) {
      _messagesStream = null;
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
    _typingSub = _db.ref('group_typing/${widget.groupId}').onValue.listen(
      (event) {
        final raw = event.snapshot.value;
        final uids = raw is Map
            ? raw.entries
                .where((e) => e.value == true && e.key != _myUid)
                .map((e) => e.key as String)
                .toList()
            : <String>[];
        _typingUids = uids;
        _typingNotifier.value = uids;
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    // عند الخروج من الجروب تُعلَّم الرسائل مقروءة
    Unread.markGroupRead(widget.groupId);
    _meVerSub?.cancel();
    _meStyleSub?.cancel();
    _chatBanSub?.cancel();
    _muteSub?.cancel();
    _reactSub?.cancel();
    _pinSub?.cancel();
    _slowSub?.cancel();
    _lastSub?.cancel();
    _cooldownTimer?.cancel();
    _cooldown.dispose();
    _savedSub?.cancel();
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      saveDraft(_myUid, widget.groupId, _controller.text);
    }
    _draftSub?.cancel();
    _ownerSub?.cancel();
    _offsetSub?.cancel();
    _expiryTimer?.cancel();
    _memberSub?.cancel();
    _bannedSub?.cancel();
    _typingSub?.cancel();
    _typingTimer?.cancel();
    _myTypingRef.remove().catchError((_) {});
    _controller.dispose();
    _typingNotifier.dispose();
    super.dispose();
  }

  // ---------- تحديد عدة رسائل ----------
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;
  // الرسائل المعروضة حالياً (تُحدَّث مع كل رسم للقائمة)
  List<Map<String, dynamic>> _visibleMessages = [];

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
      stickerFileOf('${m['text'] ?? ''}') == null;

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
        .where((m) => m['sender'] == _myUid || _canManage)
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
      await _messagesRef.child(id).remove().catchError((_) {});
      await _pinsRef.child(id).remove().catchError((_) {});
    }));
    _clearSel();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _typingSent = false;

  // ---------- المسودات ----------
  Timer? _draftTimer;
  StreamSubscription<DatabaseEvent>? _draftSub;
  bool _draftRestored = false;

  // يحفظ المسودة بعد توقف الكتابة 800 ملّي ثانية
  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      saveDraft(_myUid, widget.groupId, _controller.text);
    });
  }

  void _onTyping(String _) {
    _scheduleDraft();
    if (!_disconnectSet) {
      _disconnectSet = true;
      _myTypingRef.onDisconnect().remove().catchError((_) {});
    }
    // الكتابة تُرسل مرة واحدة فقط، لا عند كل حرف
    if (!_typingSent) {
      _typingSent = true;
      _myTypingRef.set(true).catchError((_) {});
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _typingSent = false;
      _myTypingRef.remove().catchError((_) {});
    });
  }

  Future<void> _send({String? sticker, String? presetText}) async {
    final text = presetText ??
        (sticker != null ? stickerMarker(sticker) : _controller.text.trim());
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
    final reply = _replyTo;
    if (sticker == null && presetText == null) {
      _controller.clear();
      // أُرسلت الرسالة، فالمسودة لم تعد لازمة
      _draftTimer?.cancel();
      saveDraft(_myUid, widget.groupId, '');
    }
    setState(() => _replyTo = null);

    _typingTimer?.cancel();
    _typingSent = false;
    _myTypingRef.remove().catchError((_) {});

    try {
      final msgRef = _messagesRef.push();
      // الرسالة ووقت آخر إرسال في عملية واحدة، فالقواعد تقارن بالوقت السابق
      await _db.ref().update({
        'group_messages/${widget.groupId}/${msgRef.key}': {
          'sender': _myUid,
          'text': text,
          if (reply != null) 'replyTo': reply['id'],
          'time': ServerValue.timestamp,
        },
        'group_last_msg/${widget.groupId}/$_myUid': ServerValue.timestamp,
      });
      Push.notifyGroup(widget.groupId, msgRef.key!);
    } on FirebaseException catch (e) {
      _showMessage(e.code == 'permission-denied' && _slowApplies
          ? 'الوضع البطيء مفعّل، انتظر قليلاً قبل الرسالة التالية'
          : 'تعذر الإرسال: ${e.message ?? e.code}');
    }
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
  void _showMessageOptions(Map<String, dynamic> m, bool isMe) {
    final isSticker = stickerFileOf(m['text'] ?? '') != null;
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
          if (isMe && _member == true && !isSticker &&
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
          if (_canManage && _member == true && !isSticker)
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
          if (isMe || _canManage)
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
      final snap =
          await _messagesRef.orderByChild('time').limitToLast(500).get();
      final v = snap.value;
      if (v is Map) {
        all = v.entries
            .where((e) => e.value is Map)
            .map((e) => {
                  ...Map<String, dynamic>.from(e.value as Map),
                  'id': '${e.key}',
                })
            .toList();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر البحث: $e')));
      }
      return;
    }
    if (!mounted) return;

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
      await _messagesRef.child(m['id'] as String).update({
        'text': newText,
        'edited': true,
      });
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
    try {
      await _messagesRef.child(m['id'] as String).remove();
      // إزالة تثبيت الرسالة المحذوفة معها (صاحب الرسالة أو المشرف)
      await _pinsRef.child(m['id'] as String).remove().catchError((_) {});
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
                    NameWithBadge(
                      name: g.shownName,
                      verified: g.verified,
                      style: const TextStyle(fontSize: 16),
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
        final v = mSnap.data?.snapshot.value;
        final count = v is Map ? v.length : 0;
        return Text('$count عضو', style: style);
      },
    );
  }

  // فقاعة الكتابة أسفل الرسائل مع صورة من يكتب
  Widget _typingBubble() {
    return TypingBubble(
      visible: _typingUids.isNotEmpty,
      leading: _typingUids.isEmpty
          ? null
          : UserLive(
              uid: _typingUids.first,
              builder: (context, u) => UserAvatar(user: u, radius: 16),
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
      builder: (context, u) =>
          ReplyQuote(target: t, nameOf: (_) => u.shownName),
    );
  }

  Widget _messageItem(
      Map<String, dynamic> m, Map<String, Map<String, dynamic>> byId) {
    final sender = (m['sender'] ?? '') as String;
    final isMe = sender == _myUid;

    // فقاعة الرسالة: حسب المظهر المختار للمرسل، والموثق يحصل على الفقاعة الفاخرة
    Widget bubbleFor(bool verified, String? styleId, [Widget? header]) => SwipeToReply(
      isMe: isMe,
      enabled: !_selecting &&
          stickerFileOf(m['text'] ?? '') == null &&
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
            MentionText(m['text'] ?? '', textDirection: TextDirection.rtl),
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
          const Icon(Icons.timer_outlined, size: 11, color: Colors.grey),
          const SizedBox(width: 3),
          Text(
            MessageCleanup.remainingText(m['time'], _nowMs),
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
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
                      u.verified,
                      u.bubbleStyle,
                      // اسم المرسل داخل الفقاعة (يفتح ملفه الشخصي)
                      // بدون Align حتى لا تتمدد الفقاعة بعرض الشاشة
                      GestureDetector(
                        onTap: () => openUserProfile(context, sender),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 1),
                          child: NameWithBadge(
                            name: u.shownName,
                            verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
                            badgeSize: 13,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              // الأبيض فقط في فقاعة الموثق الداكنة، والأسود في الباقي
                              color: u.verified && u.bubbleStyle == 'royal'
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
          _inputRow(),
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
                    IconButton(
                      tooltip: 'ملصقات',
                      color: Colors.white70,
                      icon: const Icon(Icons.emoji_emotions_rounded),
                      onPressed: _pickAndSend,
                    ),
                    if (_canManage)
                      IconButton(
                        tooltip: 'استطلاع',
                        color: Colors.white70,
                        icon: const Icon(Icons.poll_rounded),
                        onPressed: _createPollAndSend,
                      ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textDirection: TextDirection.rtl,
                        onChanged: _onTyping,
                        minLines: 1,
                        maxLines: 5,
                        style: const TextStyle(color: Colors.white),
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
      stream: _db.ref('join_requests/${widget.groupId}/$_myUid').onValue,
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
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final data = snap.data!;
                final byId = data.byId;

                // إخفاء الرسائل المنتهية فوراً (بدون تعديل القائمة المخزّنة)
                final now = _nowMs;
                var list = data.list;
                if (list.any((m) => MessageCleanup.isExpired(m['time'], now))) {
                  list = list
                      .where((m) => !MessageCleanup.isExpired(m['time'], now))
                      .toList();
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
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  cacheExtent: 800,
                  addAutomaticKeepAlives: false,
                  itemCount: list.length,
                  // مفتاح لكل رسالة: عند وصول رسالة جديدة تبقى العناصر القديمة كما هي
                  findChildIndexCallback: (key) {
                    if (key is ValueKey<String>) {
                      final j = indexById[key.value];
                      if (j != null) return list.length - 1 - j;
                    }
                    return null;
                  },
                  itemBuilder: (context, i) {
                    final m = list[list.length - 1 - i];
                    return RecentFade(
                      key: ValueKey<String>(m['id'] as String),
                      timeMs: m['time'] is int ? m['time'] as int : null,
                      child: _messageItem(m, byId),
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
