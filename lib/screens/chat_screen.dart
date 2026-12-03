import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'reply_widgets.dart';
import 'recent_fade.dart';

import 'bans.dart';
import 'reports.dart';
import 'social_actions.dart';
import 'verified_bubble.dart';
import 'message_cleanup.dart';
import 'chat_background.dart';
import 'mention_text.dart';
import 'presence.dart';
import 'typing_indicator.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';
import 'stickers.dart';
import 'message_pins.dart';
import 'saved_messages.dart';
import 'drafts.dart';
import 'chat_actions.dart';
import 'push.dart';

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
  late final DatabaseReference _myTypingRef =
      FirebaseDatabase.instance.ref('chats/$_chatId/typing/$_myUid');
  late final DatabaseReference _otherTypingRef =
      FirebaseDatabase.instance.ref('chats/$_chatId/typing/${widget.otherUid}');

  StreamSubscription<DatabaseEvent>? _typingSub;
  bool _otherTyping = false;

  // مدة بقاء الرسالة قبل حذفها تلقائياً
  static const Duration _messageLifetime = Duration(hours: 71);

  StreamSubscription<DatabaseEvent>? _msgSub;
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
    return _nowMs - t >= _messageLifetime.inMilliseconds;
  }

  // نص الوقت المتبقي على حذف الرسالة
  String _remainingText(Map<String, dynamic> m) {
    final t = m['time'];
    if (t is! int) return '';
    // لا يتجاوز الباقي 71 ساعة حتى لو اختلفت الساعات قليلاً
    final elapsed = (_nowMs - t).clamp(0, _messageLifetime.inMilliseconds);
    final remaining = _messageLifetime.inMilliseconds - elapsed;
    if (remaining <= 0) return 'تُحذف الآن';
    final hours = (remaining / Duration.millisecondsPerHour).ceil();
    return 'تُحذف خلال $hours ساعة';
  }

  // حذف الرسائل المنتهية من قاعدة البيانات وإخفاؤها من الشاشة
  void _purgeExpired() {
    final expired = _messages.where(_isExpired).toList();
    if (expired.isEmpty) return;
    for (final m in expired) {
      // قد تمنع قواعد الأمان حذف رسالة الطرف الآخر، لذلك نتجاهل الخطأ
      _messagesRef.child(m['id'] as String).remove().catchError((_) {});
    }
    if (mounted) {
      setState(() {
        _messages = _messages.where((m) => !_isExpired(m)).toList();
        _byId = {for (final m in _messages) m['id'] as String: m};
      });
    }
  }

  // ---------- التشفير ----------
  List<Map<String, dynamic>> _rawMessages = [];
  int _renderId = 0;

  // الرد على رسالة
  Map<String, dynamic>? _replyTo;
  // الرسائل المثبتة في هذه الدردشة (الأحدث تثبيتاً أولاً)
  List<Map<String, dynamic>> _pins = [];
  StreamSubscription<DatabaseEvent>? _pinSub;
  DatabaseReference get _pinsRef =>
      FirebaseDatabase.instance.ref('chat_pins/$_chatId');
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
    final err = await setMessagePin(
      pinsRef: _pinsRef,
      uid: _myUid,
      message: m,
      pin: !_isPinned(m['id'] as String),
    );
    if (err != null) _showMessage(err);
  }
  // من حظر من في هذه الدردشة
  StreamSubscription<DatabaseEvent>? _blockSub;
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
  static const List<String> _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  Map<String, Map<String, String>> _reactions = {};
  StreamSubscription<DatabaseEvent>? _reactSub;

  Future<void> _toggleReaction(String msgId, String emoji) async {
    final ref = FirebaseDatabase.instance
        .ref('chat_reactions/$_chatId/$msgId/$_myUid');
    try {
      // الضغط على نفس الإيموجي مرة أخرى يلغي التفاعل
      if (_reactions[msgId]?[_myUid] == emoji) {
        await ref.remove();
      } else {
        await ref.set(emoji);
      }
    } catch (_) {
      _showMessage('تعذّر حفظ التفاعل');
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
    setState(() {
      _messages = out;
      _byId = {for (final m in out) m['id'] as String: m};
    });
    _purgeExpired();
    _markSeen(_messages);
  }

  @override
  void initState() {
    super.initState();
    _banSub = watchBans(_myUid).listen((b) {
      if (mounted) setState(() => _dmBanned = b.effective.dm);
    }, onError: (_) {});
    _blockSub = FirebaseDatabase.instance
        .ref('chat_blocks/$_chatId')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _chatBlocks = v is Map ? v : {});
    }, onError: (_) {});
    _meVerSub = FirebaseDatabase.instance
        .ref('users/$_myUid/isVerified')
        .onValue
        .listen((e) {
      if (mounted) setState(() => _meVerified = e.snapshot.value == true);
    }, onError: (_) {});
    _otherVerSub = FirebaseDatabase.instance
        .ref('users/${widget.otherUid}/isVerified')
        .onValue
        .listen((e) {
      if (mounted) setState(() => _otherVerified = e.snapshot.value == true);
    }, onError: (_) {});
    // مظهر فقاعة الطرفين
    _meStyleSub = FirebaseDatabase.instance
        .ref('user_bubble_style/$_myUid')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _meStyle = v is String ? v : null);
    }, onError: (_) {});
    _otherStyleSub = FirebaseDatabase.instance
        .ref('user_bubble_style/${widget.otherUid}')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _otherStyle = v is String ? v : null);
    }, onError: (_) {});
    // إزالة حالة الكتابة تلقائياً إذا انقطع الاتصال
    _myTypingRef.onDisconnect().remove();

    _typingSub = _otherTypingRef.onValue.listen((event) {
      if (mounted) {
        setState(() => _otherTyping = event.snapshot.value == true);
      }
    }, onError: (_) {});

    _offsetSub = FirebaseDatabase.instance
        .ref('.info/serverTimeOffset')
        .onValue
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
    _reactSub = FirebaseDatabase.instance
        .ref('chat_reactions/$_chatId')
        .onValue
        .listen((e) {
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

    // الرسائل المثبتة في الدردشة
    // استعادة المسودة المحفوظة لهذه المحادثة (مرة واحدة عند الفتح)
    _draftSub = FirebaseDatabase.instance
        .ref('drafts/$_myUid/$_chatId')
        .onValue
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
    _savedSub = savedRefFor(_myUid).onValue.listen((e) {
      final v = e.snapshot.value;
      final ids = v is Map ? v.keys.map((k) => k.toString()).toSet() : <String>{};
      if (mounted) setState(() => _savedIds = ids);
    }, onError: (_) {});
    _pinSub = _pinsRef.onValue.listen((e) {
      if (mounted) setState(() => _pins = activePins(e.snapshot.value));
    }, onError: (_) {});

    // حفظ رسائل المحادثة محلياً
    _messagesRef.orderByChild('time').limitToLast(100).keepSynced(true);

    _msgSub = _messagesRef
        .orderByChild('time')
        .limitToLast(100)
        .onValue
        .listen((event) {
      final raw = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final list = raw.entries.map((e) {
        return <String, dynamic>{
          'id': e.key as String,
          ...Map<String, dynamic>.from(e.value as Map),
        };
      }).toList()
        ..sort((a, b) =>
            ((a['time'] ?? 0) as int).compareTo((b['time'] ?? 0) as int));

      _rawMessages = list;
      _render();
    });

    // فتح المحادثة يزيل علامة «غير مقروءة» التي وضعها المستخدم
    FirebaseDatabase.instance
        .ref('chat_marked_unread/$_myUid/$_chatId')
        .remove()
        .catchError((_) {});

    _clearedSub = FirebaseDatabase.instance
        .ref('chat_cleared/$_myUid/$_chatId')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      _clearedAt = v is num ? v.toInt() : 0;
      _render();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _clearedSub?.cancel();
    _reactSub?.cancel();
    _pinSub?.cancel();
    _savedSub?.cancel();
    // حفظ المسودة فوراً عند الخروج، لا بعد انتهاء المؤقت
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      saveDraft(_myUid, _chatId, _controller.text);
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
    _myTypingRef.remove();
    _controller.dispose();
    super.dispose();
  }

  // تعليم رسائل الطرف الآخر كمستلمة ومقروءة
  void _markSeen(List<Map<String, dynamic>> list) {
    for (final m in list) {
      if (m['sender'] != _myUid && m['delivered'] != true) {
        _messagesRef.child(m['id'] as String).child('delivered').set(true);
      }
      if (m['sender'] != _myUid && m['seen'] != true) {
        _messagesRef.child(m['id'] as String).child('seen').set(true);
      }
    }
  }

  // علامة حالة رسالتي: ✓ مُرسلة، ✓✓ مُستلمة، ✓✓ زرقاء مقروءة
  Widget _tick(Map<String, dynamic> m) {
    if (m['seen'] == true) {
      return const Icon(Icons.done_all, size: 14, color: Colors.lightBlueAccent);
    }
    if (m['delivered'] == true) {
      return const Icon(Icons.done_all, size: 14, color: Colors.grey);
    }
    return const Icon(Icons.check, size: 14, color: Colors.grey);
  }

  bool _typingSent = false;

  // ---------- المسودات ----------
  Timer? _draftTimer;
  StreamSubscription<DatabaseEvent>? _draftSub;
  bool _draftRestored = false;

  // يحفظ المسودة بعد توقف الكتابة 800 ملّي ثانية (لتقليل الكتابة على الخادم)
  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      saveDraft(_myUid, _chatId, _controller.text);
    });
  }

  void _onTyping(String _) {
    _scheduleDraft();
    // الكتابة تُرسل مرة واحدة فقط، لا عند كل حرف
    if (!_typingSent) {
      _typingSent = true;
      _myTypingRef.set(true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _typingSent = false;
      _myTypingRef.remove();
    });
  }

  Future<void> _send({String? sticker}) async {
    final text = sticker != null ? stickerMarker(sticker) : _controller.text.trim();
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
    if (sticker == null) {
      _controller.clear();
      // أُرسلت الرسالة، فالمسودة لم تعد لازمة
      _draftTimer?.cancel();
      saveDraft(_myUid, _chatId, '');
    }
    setState(() => _replyTo = null);

    _typingTimer?.cancel();
    _typingSent = false;
    _myTypingRef.remove();

    try {
      final msgRef = _messagesRef.push();
      await msgRef.set({
        'sender': _myUid,
        'text': text,
        if (reply != null) 'replyTo': reply['id'],
        'time': ServerValue.timestamp,
      });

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
      Push.notifyPrivate(_chatId, msgRef.key!);
    } catch (e) {
      if (mounted && sticker == null && _controller.text.isEmpty) _controller.text = text;
      _showMessage('تعذر الإرسال: $e');
    }
  }

  // اختيار ملصق من لوحة الملصقات وإرساله فوراً
  Future<void> _pickAndSend() async {
    final file = await pickSticker(context);
    if (file == null || !mounted) return;
    await _send(sticker: file);
  }

  // قائمة منبثقة وسط الشاشة: نسخ، إبلاغ (للآخرين)، تعديل وحذف (لرسائلي)
  void _showMessageOptions(Map<String, dynamic> m) {
    final isMe = m['sender'] == _myUid;
    final isSticker = stickerFileOf(m['text'] ?? '') != null;
    final locked = m['locked'] == true;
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
          if (isMe && !locked && !isSticker)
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
          if (!locked && !isSticker)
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
          if (isMe)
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
      await _messagesRef.child(m['id'] as String).update({
        'text': newText,
        'v': null,
        'c': null,
        'n': null,
        'm': null,
        'sk': null,
        'rk': null,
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
      // إزالة تثبيت الرسالة المحذوفة معها
      await _pinsRef.child(m['id'] as String).remove().catchError((_) {});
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
      stickerFileOf('${m['text'] ?? ''}') == null && m['locked'] != true;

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
    final mine = _selectedMsgs().where((m) => m['sender'] == _myUid).toList();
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
      await _messagesRef.child(id).remove().catchError((_) {});
      await _pinsRef.child(id).remove().catchError((_) {});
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
        builder: (context, pres) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _otherTyping
              ? const Padding(
                  key: ValueKey('typing'),
                  padding: EdgeInsets.only(top: 6),
                  child: TypingDots(color: Colors.white, size: 6),
                )
              : Text(
                  presenceText(pres),
                  key: const ValueKey('presence'),
                  style: TextStyle(
                    fontSize: 12,
                    color: isOnline(pres) ? Colors.greenAccent : Colors.white70,
                  ),
                ),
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
        toolbarHeight: 76,
        backgroundColor: const Color(0xFF0C1B36),
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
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
                      NameWithBadge(
                        name: u.name.isEmpty ? shownName : u.name,
                        verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
                        style: const TextStyle(fontSize: 16),
                      ),
                      UsernameText(
                        username: u.username,
                        style: const TextStyle(fontSize: 12, color: Colors.white70),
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
            child: ListView.builder(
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
                  child: Align(
                  alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment:
                        isMe ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                    children: [
                      SwipeToReply(
                        isMe: isMe,
                        enabled: !_selecting && stickerFileOf(m['text'] ?? '') == null,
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
                          isMe: isMe,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (m['replyTo'] is String)
                                ReplyQuote(
                                  target: _findById(m['replyTo'] as String),
                                  nameOf: (s) =>
                                      s == _myUid ? 'أنت' : widget.otherName,
                                ),
                              if (m['forwarded'] == true)
                                const Text(
                                  'مُعاد توجيهها',
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontStyle: FontStyle.italic,
                                      color: Colors.grey),
                                ),
                              messageBody(m['text'] ?? '', textDirection: TextDirection.rtl),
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
                      _reactionRow(m['id'] as String),
                      // الوقت المتبقي على حذف الرسالة (خارج الفقاعة)
                      Padding(
                        padding:
                            const EdgeInsets.only(top: 2, bottom: 4, left: 4, right: 4),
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
                  ),
                  ),
                );
              },
            ),
          ),
          _blockBar(),
          _replyBar(),
          TypingBubble(visible: _otherTyping),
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
                            color: Colors.white70,
                            icon: const Icon(Icons.emoji_emotions_rounded),
                            onPressed: _pickAndSend,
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
                  Container(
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
                      onPressed: () => _send(),
                    ),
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
