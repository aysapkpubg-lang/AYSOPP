import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../mivo/mivo_account_info.dart';
import '../mivo/mivo_firebase.dart';
import '../mivo/mivo_follows.dart';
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
    }, onError: (_) {
      // تعذرت القراءة: لا يبقى التحميل دون نهاية
      if (mounted) setState(() => _items ??= const []);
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

  // 0 = الكل، 1 = الإعجابات، 2 = التعليقات، 3 = المتابعون
  int _filter = 0;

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
        centerTitle: true,
        title: const Text('الإشعارات',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      body: Column(
        children: [
          _filters(),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: items == null
                  ? const _LoadingNotices()
                  : _list(items),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    const labels = ['الكل', 'الإعجابات', 'التعليقات', 'المتابعون'];
    // تمرير أفقي حتى لا تفيض الأزرار على الشاشات الضيقة
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: GestureDetector(
                onTap: () => setState(() => _filter = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color:
                        _filter == i ? Colors.white : const Color(0xFF161616),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: _filter == i ? Colors.black : Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _list(List<_MivoNotice> all) {
    final items = all.where((n) {
      if (_filter == 0) return true;
      final isComment = n.type == 'comment' || n.type == 'reply';
      if (_filter == 3) return n.type == 'follow';
      return _filter == 2 ? isComment : n.type == 'like';
    }).toList();
    if (items.isEmpty) return _EmptyNotices(key: ValueKey('empty$_filter'));
    return ListView.builder(
      key: ValueKey('list$_filter'),
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: items.length,
      // يحافظ على حالة كل إشعار (مثل رد قيد الكتابة) عند وصول إشعار جديد
      findChildIndexCallback: (key) {
        final index =
            items.indexWhere((n) => key == ValueKey<String>(n.id));
        return index < 0 ? null : index;
      },
      itemBuilder: (_, i) {
        final n = items[i];
        final section = _section(n.time);
        final showHeader = i == 0 || _section(items[i - 1].time) != section;
        return Column(
          key: ValueKey<String>(n.id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  section,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
            if (n.type == 'follow')
              _FollowNoticeTile(notice: n, profile: _profiles[n.fromUid])
            else
              _NoticeTile(
                key: const ValueKey('tile'),
                notice: n,
                profile: _profiles[n.fromUid],
              ),
          ],
        );
      },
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
  const _NoticeTile({super.key, required this.notice, required this.profile});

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
                // صورة المرسل مع شارة صغيرة توضح نوع الإشعار
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    MivoAvatar(profile: profile, radius: 24),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: isComment || isReply
                              ? const Color(0xFF2D8CFF)
                              : const Color(0xFFFF2D55),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black, width: 2),
                        ),
                        child: Icon(
                          isReply
                              ? Icons.reply_rounded
                              : isComment
                                  ? Icons.mode_comment_rounded
                                  : Icons.favorite_rounded,
                          color: Colors.white,
                          size: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail.isEmpty ? action : '$action $detail',
                        textDirection: TextDirection.rtl,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatTime(_n.time),
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 12),
                      ),
                      if (_isCommentLike) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _pill(
                              icon: Icons.reply_rounded,
                              label: 'رد',
                              onTap: () =>
                                  setState(() => _replying = !_replying),
                            ),
                            const SizedBox(width: 8),
                            _pill(
                              icon: liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              iconColor: liked
                                  ? const Color(0xFFFF2D55)
                                  : Colors.white70,
                              label: '${_likers.length}',
                              onTap: _toggleLike,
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
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 48,
                    height: 64,
                    color: Colors.white12,
                    child: _n.videoId.isEmpty
                        ? const Icon(Icons.play_circle_outline_rounded,
                            color: Colors.white54)
                        : MivoVideoCover(videoId: _n.videoId),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: _replying
                  ? _replyBox()
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color iconColor = Colors.white70,
  }) {
    return Material(
      color: const Color(0xFF161616),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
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

/// إشعار متابعة: صورة + اسم + «بدأ بمتابعتك» + زر رد المتابعة.
class _FollowNoticeTile extends StatelessWidget {
  const _FollowNoticeTile({required this.notice, required this.profile});

  final _MivoNotice notice;
  final MivoProfile? profile;

  @override
  Widget build(BuildContext context) {
    final name = profile?.shownName.isNotEmpty == true
        ? profile!.shownName
        : 'مستخدم';
    return InkWell(
      onTap: notice.fromUid.isEmpty
          ? null
          : () => openMifoProfile(context, notice.fromUid),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          textDirection: TextDirection.rtl,
          children: [
            MivoAvatar(profile: profile, radius: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'بدأ بمتابعتك · ${_formatTime(notice.time)}',
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            MivoFollowButton(uid: notice.fromUid),
          ],
        ),
      ),
    );
  }
}

class _EmptyNotices extends StatelessWidget {
  const _EmptyNotices({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: const BoxDecoration(
              color: Color(0xFF161616),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.notifications_none_rounded,
                size: 44, color: Colors.white70),
          ),
          const SizedBox(height: 16),
          const Text(
            'لا توجد إشعارات بعد',
            style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'ستظهر هنا الإعجابات والتعليقات والمتابعات',
            textDirection: TextDirection.rtl,
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// هيكل تحميل نابض بشكل الإشعارات بدل دائرة التحميل.
class _LoadingNotices extends StatefulWidget {
  const _LoadingNotices();

  @override
  State<_LoadingNotices> createState() => _LoadingNoticesState();
}

class _LoadingNoticesState extends State<_LoadingNotices>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Widget _box(double width, double height, [double radius = 6]) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 1).animate(_pulse),
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 7,
        itemBuilder: (_, __) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _box(48, 48, 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _box(120, 12),
                    const SizedBox(height: 8),
                    _box(180, 10),
                  ],
                ),
              ),
              _box(48, 64, 10),
            ],
          ),
        ),
      ),
    );
  }
}

/// قسم الإشعار حسب تاريخه.
String _section(int ms) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  if (!d.isBefore(today)) return 'اليوم';
  if (d.isAfter(today.subtract(const Duration(days: 7)))) return 'هذا الأسبوع';
  return 'أقدم';
}

/// وقت نسبي مختصر، والتاريخ الكامل لما هو أقدم من أسبوع.
String _formatTime(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} ي';
  return '${d.day}/${d.month}/${d.year}';
}
