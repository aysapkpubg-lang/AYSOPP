import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../mivo/mivo_account_info.dart';
import '../mivo/mivo_firebase.dart';
import 'mifo_comment_actions.dart';
import 'mifo_profile_tab.dart';
import 'mifo_screen.dart';

/// تبويب الإشعارات في ميفو، بأسلوب تيك توك:
/// صورة المستخدم والاسم ونص الإجراء، وغلاف الفيديو على اليمين.
/// في إشعارات التعليق والرد: زر رد وزر إعجاب يعملان من داخل الإشعار.
/// يقرأ من قاعدة ميفو فقط (mivo_notifications/<uid>)، ولا يستخدم إشعارات الدردشات.
class MivoNotificationsTab extends StatefulWidget {
  const MivoNotificationsTab({super.key});

  @override
  State<MivoNotificationsTab> createState() => _MivoNotificationsTabState();
}

class _MivoNotificationsTabState extends State<MivoNotificationsTab> {
  StreamSubscription<DatabaseEvent>? _sub;
  List<_MivoNotice>? _items;
  // معرّف المستخدم -> ملفه العام (الاسم والصورة)، يُحمَّل مرة واحدة
  final Map<String, MivoProfile> _profiles = {};
  final Set<String> _pendingProfiles = {};

  @override
  void initState() {
    super.initState();
    _bind();
  }

  Future<void> _bind() async {
    await MivoFirebase.init();
    if (!mounted) return;
    final uid = MivoFirebase.currentUid;
    if (uid == null || uid.isEmpty) {
      setState(() => _items = const []);
      return;
    }
    _sub = MivoFirebase.db!
        .ref('mivo_notifications/$uid')
        .limitToLast(100)
        .onValue
        .listen((e) {
      final raw = e.snapshot.value;
      final list = <_MivoNotice>[];
      if (raw is Map) {
        raw.forEach((key, value) {
          if (value is Map) list.add(_MivoNotice.fromMap(key.toString(), value));
        });
      }
      // الأحدث أولاً
      list.sort((a, b) => b.time.compareTo(a.time));
      if (!mounted) return;
      setState(() => _items = list);
      for (final n in list) {
        _loadProfile(n.fromUid);
      }
    });
  }

  Future<void> _loadProfile(String uid) async {
    if (uid.isEmpty || _profiles.containsKey(uid) || _pendingProfiles.contains(uid)) {
      return;
    }
    _pendingProfiles.add(uid);
    try {
      final profile = await MivoProfiles.fetch(uid);
      if (mounted) setState(() => _profiles[uid] = profile);
    } catch (_) {
      // بدون الملف تظهر صورة افتراضية واسم عام
    } finally {
      _pendingProfiles.remove(uid);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('الإشعارات', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : items.isEmpty
              ? const _EmptyNotices()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _NoticeTile(
                    notice: items[i],
                    profile: _profiles[items[i].fromUid],
                  ),
                ),
    );
  }
}

class _MivoNotice {
  const _MivoNotice({
    required this.id,
    required this.type,
    required this.fromUid,
    required this.videoId,
    required this.commentId,
    required this.text,
    required this.time,
  });

  final String id;
  final String type;
  final String fromUid;
  final String videoId;
  final String commentId;
  final String text;
  final int time;

  factory _MivoNotice.fromMap(String id, Map value) {
    final t = value['time'];
    return _MivoNotice(
      id: id,
      type: '${value['type'] ?? ''}',
      fromUid: '${value['fromUid'] ?? ''}',
      videoId: '${value['videoId'] ?? ''}',
      commentId: '${value['commentId'] ?? ''}',
      text: '${value['text'] ?? ''}',
      time: t is num ? t.toInt() : 0,
    );
  }
}

class _NoticeTile extends StatefulWidget {
  const _NoticeTile({required this.notice, required this.profile});

  final _MivoNotice notice;
  final MivoProfile? profile;

  @override
  State<_NoticeTile> createState() => _NoticeTileState();
}

class _NoticeTileState extends State<_NoticeTile> {
  StreamSubscription<DatabaseEvent>? _likesSub;
  Set<String> _likers = {};
  String _uid = '';
  bool _replying = false;
  bool _sending = false;
  final TextEditingController _input = TextEditingController();

  _MivoNotice get _n => widget.notice;

  // زر الرد والإعجاب يظهران فقط للتعليق والرد الذي يعرف معرّفه
  bool get _isCommentLike => (_n.type == 'comment' || _n.type == 'reply') && _n.commentId.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_isCommentLike) _bindLikes();
  }

  Future<void> _bindLikes() async {
    await MivoFirebase.init();
    if (!mounted) return;
    _uid = MivoFirebase.currentUid ?? '';
    _likesSub = MivoFirebase.db!
        .ref('mivo_comment_likes/${_n.videoId}/${_n.commentId}')
        .onValue
        .listen((e) {
      final raw = e.snapshot.value;
      final set = <String>{};
      if (raw is Map) {
        for (final k in raw.keys) {
          set.add('$k');
        }
      }
      if (mounted) setState(() => _likers = set);
    });
  }

  @override
  void dispose() {
    _likesSub?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleLike() async {
    if (_uid.isEmpty) return;
    final liked = _likers.contains(_uid);
    try {
      await MifoCommentActions.toggleLike(
        videoId: _n.videoId,
        commentId: _n.commentId,
        uid: _uid,
        liked: liked,
      );
    } catch (_) {
      _snack('تعذر تسجيل الإعجاب');
    }
  }

  Future<void> _sendReply() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await MifoCommentActions.reply(
        videoId: _n.videoId,
        targetCommentId: _n.commentId,
        text: text,
      );
      if (!mounted) return;
      _input.clear();
      setState(() => _replying = false);
      _snack('تم إرسال الرد');
    } catch (_) {
      _snack('تعذر إرسال الرد');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final name = profile?.shownName.isNotEmpty == true ? profile!.shownName : 'مستخدم';
    final isComment = _n.type == 'comment';
    final isReply = _n.type == 'reply';
    final action = isReply
        ? 'رد:'
        : isComment
            ? 'علّق:'
            : 'أعجب بالفيديو الخاص بك.';
    final detail = isComment || isReply ? _n.text : '';
    // الإعجاب يفتح الفيديو، والتعليق والرد يفتحان الفيديو على التعليق المحدد
    final highlight = _isCommentLike ? _n.commentId : null;
    final liked = _likers.contains(_uid);

    return InkWell(
      onTap: _n.videoId.isEmpty
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MifoFeedScreen(
                    videoId: _n.videoId,
                    highlightCommentId: highlight,
                  ),
                ),
              ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MivoAvatar(profile: profile, radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14, height: 1.35),
                          children: [
                            TextSpan(
                              text: name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: '  $action'),
                            if (detail.isNotEmpty)
                              TextSpan(
                                text: ' $detail',
                                style: const TextStyle(color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatTime(_n.time),
                        style: const TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                      if (_isCommentLike) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => setState(() => _replying = !_replying),
                              child: const Text(
                                'رد',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            GestureDetector(
                              onTap: _toggleLike,
                              behavior: HitTestBehavior.opaque,
                              child: Row(
                                children: [
                                  Icon(
                                    liked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: liked ? Colors.redAccent : Colors.white54,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${_likers.length}',
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // غلاف الفيديو على اليمين، كما في تيك توك
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 44,
                    height: 58,
                    color: Colors.white12,
                    child: _n.videoId.isEmpty
                        ? const Icon(Icons.play_circle_outline_rounded,
                            color: Colors.white54)
                        : MivoVideoCover(videoId: _n.videoId),
                  ),
                ),
              ],
            ),
            if (_replying) _replyBox(),
          ],
        ),
      ),
    );
  }

  Widget _replyBox() {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, right: 34),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              autofocus: true,
              maxLength: 500,
              minLines: 1,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'اكتب ردك...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                border: border,
                enabledBorder: border,
                focusedBorder: border,
              ),
            ),
          ),
          IconButton(
            onPressed: _sending ? null : _sendReply,
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _EmptyNotices extends StatelessWidget {
  const _EmptyNotices();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notifications_none_rounded, size: 56, color: Colors.white38),
          SizedBox(height: 12),
          Text(
            'لا توجد إشعارات بعد',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

String _formatTime(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}';
}
