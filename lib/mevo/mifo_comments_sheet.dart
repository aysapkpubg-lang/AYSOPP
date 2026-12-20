import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../mivo/mivo_account_info.dart';
import '../mivo/mivo_firebase.dart';
import 'mifo_profile_tab.dart' show openMifoProfile;

/// أقصى طول للتعليق الواحد.
const int kMifoCommentMaxLength = 500;

class _Comment {
  _Comment({
    required this.id,
    required this.uid,
    required this.text,
    required this.time,
    this.replyTo,
  });

  final String id;
  final String uid;
  final String text;
  final int time;
  // معرّف التعليق الأصلي إذا كان هذا رداً، وإلا null
  final String? replyTo;
}

/// توهج خفيف يظهر مرة واحدة ثم يختفي، لتمييز التعليق المحدد
class _CommentGlow extends StatelessWidget {
  const _CommentGlow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 1800),
      builder: (context, v, child) {
        // المنحنى يصعد من 0 إلى 1 ثم يعود إلى 0
        final glow = math.sin(v * math.pi);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white.withOpacity(0.07 * glow),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withOpacity(0.25 * glow),
                blurRadius: 14 * glow,
                spreadRadius: 1 * glow,
              ),
            ],
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// نافذة التعليقات على فيديو ميفو، تنزل من أسفل الشاشة.
class MifoCommentsSheet extends StatefulWidget {
  const MifoCommentsSheet({
    super.key,
    required this.videoId,
    this.highlightCommentId,
  });

  final String videoId;
  // تعليق يُفتح عليه التنزيل مع توهج خفيف (من إشعار تعليق أو رد)
  final String? highlightCommentId;

  static Future<void> show(BuildContext context,
      {required String videoId, String? highlightCommentId}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => MifoCommentsSheet(
        videoId: videoId,
        highlightCommentId: highlightCommentId,
      ),
    );
  }

  @override
  State<MifoCommentsSheet> createState() => _MifoCommentsSheetState();
}

class _MifoCommentsSheetState extends State<MifoCommentsSheet> {
  FirebaseDatabase? _db;
  String _uid = '';
  // صاحب الفيديو: هو وحده يحذف التعليقات
  String _ownerId = '';
  final _input = TextEditingController();

  final Map<String, MivoProfile> _users = {};
  final Set<String> _pendingUsers = {};

  // توهج التعليق المحدد عند فتحه من إشعار
  final GlobalKey _highlightKey = GlobalKey();
  bool _scrolledToHighlight = false;

  List<_Comment> _comments = [];
  // معرّف التعليق -> مجموعة من عملوا إعجاباً به
  Map<String, Set<String>> _commentLikes = {};

  // الرد: معرّف التعليق الأصلي والاسم المعروض
  String? _replyToId;
  String? _replyToName;
  // صاحب العنصر الذي تم الرد عليه (تعليق أو رد)، ليصله الإشعار
  String? _replyTargetUid;
  bool _sending = false;
  // تعليقات قيد الحذف، تظهر باهتة حتى تختفي
  final Set<String> _deleting = {};

  StreamSubscription<DatabaseEvent>? _commentsSub;
  StreamSubscription<DatabaseEvent>? _likesSub;
  StreamSubscription<DatabaseEvent>? _ownerSub;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  Future<void> _bind() async {
    await MivoFirebase.init();
    if (!mounted) return;
    final db = MivoFirebase.db!;
    setState(() {
      _db = db;
      _uid = MivoFirebase.currentUid ?? '';
    });
    _ownerSub = db
        .ref('mivo_videos/${widget.videoId}/ownerId')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      if (mounted) setState(() => _ownerId = v is String ? v : '');
    });
    _commentsSub = db
        .ref('mivo_comments/${widget.videoId}')
        .onValue
        .listen(_onCommentsData);
    _likesSub = db
        .ref('mivo_comment_likes/${widget.videoId}')
        .onValue
        .listen(_onCommentLikesData);
  }

  @override
  void dispose() {
    _commentsSub?.cancel();
    _likesSub?.cancel();
    _ownerSub?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _onCommentsData(DatabaseEvent event) {
    final raw = event.snapshot.value;
    final list = <_Comment>[];
    if (raw is Map) {
      raw.forEach((key, value) {
        if (value is! Map) return;
        final text = value['text'];
        final uid = value['uid'];
        if (text is! String || uid is! String) return;
        final time = value['time'];
        final replyTo = value['replyTo'];
        list.add(_Comment(
          id: '$key',
          uid: uid,
          text: text,
          time: time is num ? time.toInt() : 0,
          replyTo: replyTo is String ? replyTo : null,
        ));
      });
    }
    list.sort((a, b) => a.time.compareTo(b.time));
    for (final c in list) {
      _ensureUser(c.uid);
    }
    if (!mounted) return;
    setState(() => _comments = list);
    // الانتقال إلى التعليق المحدد مرة واحدة بعد ظهوره
    final target = widget.highlightCommentId;
    if (target != null && !_scrolledToHighlight && list.any((c) => c.id == target)) {
      _scrolledToHighlight = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _highlightKey.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            alignment: 0.3,
          );
        }
      });
    }
  }

  void _onCommentLikesData(DatabaseEvent event) {
    final raw = event.snapshot.value;
    final map = <String, Set<String>>{};
    if (raw is Map) {
      raw.forEach((commentId, likers) {
        if (likers is Map) {
          map['$commentId'] = likers.keys.map((k) => '$k').toSet();
        }
      });
    }
    if (!mounted) return;
    setState(() => _commentLikes = map);
  }

  // تحميل اسم المعلّق مرة واحدة من mivo_users
  void _ensureUser(String uid) {
    if (_users.containsKey(uid) || _pendingUsers.contains(uid)) return;
    _pendingUsers.add(uid);
    () async {
      try {
        final profile = await MivoProfiles.fetch(uid);
        if (!mounted) return;
        setState(() => _users[uid] = profile);
      } catch (_) {
        // يبقى التعليق ظاهراً دون اسم إن تعذر التحميل
      } finally {
        _pendingUsers.remove(uid);
      }
    }();
  }

  void _startReply(_Comment c) {
    setState(() {
      // الرد على رد يُحفظ تحت التعليق الأصلي حتى يبقى الشكل مسطحاً
      _replyToId = c.replyTo ?? c.id;
      _replyToName = _users[c.uid]?.shownName ?? '';
      _replyTargetUid = c.uid;
    });
  }

  void _cancelReply() {
    setState(() {
      _replyToId = null;
      _replyToName = null;
      _replyTargetUid = null;
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || _uid.isEmpty || _db == null) return;
    setState(() => _sending = true);
    try {
      final newRef = _db!.ref('mivo_comments/${widget.videoId}').push();
      await newRef.set({
        'uid': _uid,
        'text': text,
        'time': ServerValue.timestamp,
        if (_replyToId != null) 'replyTo': _replyToId,
      });

      // الرد: يُشعَر صاحب التعليق الأصلي (في أي فيديو)، ولا إشعار عند الرد على نفسك
      // صاحب العنصر الذي اخترته للرد (تعليق أو رد) هو من يصله الإشعار
      final String? parentUid = _replyTargetUid;
      if (parentUid != null && parentUid.isNotEmpty && parentUid != _uid) {
        _db!.ref('mivo_notifications/$parentUid').push().set({
          'type': 'reply',
          'fromUid': _uid,
          'videoId': widget.videoId,
          'commentId': newRef.key,
          'text': text,
          'time': ServerValue.timestamp,
          'read': false,
        }).catchError((_) {});
      }

      // إشعار صاحب الفيديو بالتعليق (ولا يتكرر إن كان هو صاحب التعليق الأصلي)
      if (_ownerId.isNotEmpty && _ownerId != _uid && _ownerId != parentUid) {
        _db!.ref('mivo_notifications/$_ownerId').push().set({
          'type': 'comment',
          'fromUid': _uid,
          'videoId': widget.videoId,
          'commentId': newRef.key,
          'text': text,
          'time': ServerValue.timestamp,
          'read': false,
        }).catchError((_) {});
      }
      _input.clear();
      _cancelReply();
    } catch (_) {
      _snack('تعذر إرسال التعليق');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // حذف تعليق (لصاحب الفيديو فقط) مع ردوده وإعجاباته دفعة واحدة
  Future<void> _deleteComment(_Comment c) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف التعليق'),
          content: Text(c.replyTo == null
              ? 'سيُحذف التعليق وكل الردود عليه. لا يمكن التراجع.'
              : 'سيُحذف هذا الرد. لا يمكن التراجع.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('حذف',
                  style: TextStyle(color: Colors.redAccent)),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || _db == null) return;

    final ids = [
      c.id,
      ..._comments.where((r) => r.replyTo == c.id).map((r) => r.id),
    ];
    if (ids.contains(_replyToId)) _cancelReply();
    setState(() => _deleting.addAll(ids));
    try {
      await _db!.ref().update({
        for (final id in ids) ...{
          'mivo_comments/${widget.videoId}/$id': null,
          'mivo_comment_likes/${widget.videoId}/$id': null,
        },
      });
    } catch (_) {
      _snack('تعذر حذف التعليق');
    } finally {
      if (mounted) setState(() => _deleting.removeAll(ids));
    }
  }

  Future<void> _toggleCommentLike(String commentId, bool liked) async {
    if (_uid.isEmpty || _db == null) return;
    final ref =
        _db!.ref('mivo_comment_likes/${widget.videoId}/$commentId/$_uid');
    try {
      if (liked) {
        await ref.remove();
      } else {
        await ref.set(true);
      }
    } catch (_) {
      _snack('تعذر تسجيل الإعجاب');
    }
  }

  List<Widget> _buildList() {
    final topLevel = _comments.where((c) => c.replyTo == null).toList()
      ..sort((a, b) => b.time.compareTo(a.time)); // الأحدث أولاً
    final widgets = <Widget>[];
    for (final top in topLevel) {
      widgets.add(_commentTile(top, isReply: false));
      final replies = _comments.where((c) => c.replyTo == top.id);
      for (final r in replies) {
        widgets.add(_commentTile(r, isReply: true));
      }
    }
    return widgets;
  }

  Widget _commentTile(_Comment c, {required bool isReply}) {
    final tile = _commentRow(c, isReply: isReply);
    if (c.id == widget.highlightCommentId) {
      return _CommentGlow(key: _highlightKey, child: tile);
    }
    return tile;
  }

  Widget _commentRow(_Comment c, {required bool isReply}) {
    final user = _users[c.uid];
    final likers = _commentLikes[c.id] ?? <String>{};
    final liked = likers.contains(_uid);
    final radius = isReply ? 14.0 : 18.0;
    final isOwner = _uid.isNotEmpty && _uid == _ownerId;

    return AnimatedOpacity(
      key: ValueKey(c.id),
      opacity: _deleting.contains(c.id) ? 0.35 : 1,
      duration: const Duration(milliseconds: 200),
      child: Padding(
        padding: EdgeInsets.only(right: isReply ? 40 : 0, bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => openMifoProfile(context, c.uid),
              child: MivoAvatar(profile: user, radius: radius),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?.shownName ?? '...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    c.text,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => _startReply(c),
                        child: const Text(
                          'رد',
                          style: TextStyle(
                            color: Colors.white54,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (isOwner) ...[
                        const SizedBox(width: 20),
                        GestureDetector(
                          onTap: _deleting.contains(c.id)
                              ? null
                              : () => _deleteComment(c),
                          child: const Text(
                            'حذف',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Column(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _toggleCommentLike(c.id, liked),
                  icon: Icon(
                    liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: liked ? Colors.white : Colors.white54,
                    size: 18,
                  ),
                ),
                Text(
                  '${likers.length}',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _replyBanner() {
    final name = (_replyToName ?? '').isEmpty ? 'تعليق' : _replyToName!;
    return Container(
      color: Colors.white10,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'الرد على $name',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _cancelReply,
            icon: const Icon(Icons.close_rounded,
                color: Colors.white70, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _inputBar() {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              maxLength: kMifoCommentMaxLength,
              minLines: 1,
              maxLines: 4,
              style: const TextStyle(color: Colors.white),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'أضف تعليقاً...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: border,
                enabledBorder: border,
                focusedBorder: border,
              ),
            ),
          ),
          IconButton(
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.7;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SafeArea(
          child: SizedBox(
            height: height,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'التعليقات (${_comments.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                const Divider(height: 1, color: Colors.white12),
                Expanded(
                  child: _comments.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد تعليقات بعد',
                            style: TextStyle(color: Colors.white70),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: _buildList(),
                        ),
                ),
                const Divider(height: 1, color: Colors.white12),
                if (_replyToId != null) _replyBanner(),
                _inputBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
