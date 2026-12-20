import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../mivo/mivo_account_info.dart';
import '../mivo/blomp_uploader.dart';
import '../mivo/mivo_firebase.dart';
import 'mifo_comments_sheet.dart';
import 'mivo_notifications_tab.dart';
import 'mivo_publish_screen.dart';
import 'mifo_profile_tab.dart';

/// شاشة ميفو: فيدات عمودية بالتمرير لأعلى ولأسفل، من قاعدة ميفو فقط.
class MifoScreen extends StatefulWidget {
  const MifoScreen({super.key});

  @override
  State<MifoScreen> createState() => _MifoScreenState();
}

class _MifoScreenState extends State<MifoScreen> {
  // 0 = ميفو، 1 = الإشعارات، 2 = حسابي
  int _tab = 0;

  void _onDestinationSelected(int i) {
    // ترتيب الأزرار الآن: 0 حسابي، 1 الإشعارات، 2 نشر، 3 ميفو
    // زر النشر ليس تبويباً: يفتح شاشة النشر ويبقى التبويب الحالي كما هو
    if (i == 2) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MivoPublishScreen()),
      );
      return;
    }
    // _tab الداخلي: 0 ميفو، 1 الإشعارات، 2 حسابي
    setState(() => _tab = i == 3 ? 0 : (i == 1 ? 1 : 2));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _tab,
        children: [
          // قسم ميفو: الفيديوهات العمودية
          _MifoFeed(active: _tab == 0),
          // قسم الإشعارات: الإعجابات والتعليقات على فيديوهاتك
          const MivoNotificationsTab(),
          // قسم حسابي: صفحة حساب بأسلوب تيك توك
          const MifoProfileTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.black,
        indicatorColor: Colors.white24,
        // _tab: 0 ميفو، 1 الإشعارات، 2 حسابي
        selectedIndex: _tab == 0 ? 3 : (_tab == 1 ? 1 : 0),
        onDestinationSelected: _onDestinationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded, color: Colors.white70),
            selectedIcon: Icon(Icons.person_rounded, color: Colors.white),
            label: 'حسابي',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded, color: Colors.white70),
            selectedIcon: Icon(Icons.notifications_rounded, color: Colors.white),
            label: 'الإشعارات',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined, color: Colors.white70),
            selectedIcon: Icon(Icons.add_box_rounded, color: Colors.white),
            label: 'نشر',
          ),
          NavigationDestination(
            icon: Icon(Icons.play_circle_outline_rounded, color: Colors.white70),
            selectedIcon: Icon(Icons.play_circle_rounded, color: Colors.white),
            label: 'ميفو',
          ),
        ],
      ),
    );
  }
}

/// قائمة الفيديوهات في ميفو، من mivo_videos.
class _MifoFeed extends StatefulWidget {
  const _MifoFeed({required this.active});

  final bool active;

  @override
  State<_MifoFeed> createState() => _MifoFeedState();
}

class _MifoFeedState extends State<_MifoFeed> {
  StreamSubscription<DatabaseEvent>? _sub;
  List<String>? _ids;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  Future<void> _bind() async {
    await MivoFirebase.init();
    if (!mounted) return;
    _sub = MivoFirebase.db!.ref('mivo_videos').onValue.listen((e) {
      final raw = e.snapshot.value;
      final ids = <String>[];
      if (raw is Map) {
        for (final key in raw.keys) {
          ids.add(key.toString());
        }
      }
      if (mounted) setState(() => _ids = ids);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ids = _ids;
    if (ids == null) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (ids.isEmpty) return const _EmptyFeed();
    return PageView.builder(
      scrollDirection: Axis.vertical,
      itemCount: ids.length,
      itemBuilder: (_, i) => _MifoVideoPage(
        videoId: ids[i],
        active: widget.active,
      ),
    );
  }
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.video_library_outlined, size: 56, color: Colors.white38),
          SizedBox(height: 12),
          Text(
            'لا توجد فيديوهات بعد',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _MifoVideoPage extends StatefulWidget {
  const _MifoVideoPage({required this.videoId, this.active = true});

  final String videoId;
  // الفيديو يعمل فقط والقسم ظاهر
  final bool active;

  @override
  State<_MifoVideoPage> createState() => _MifoVideoPageState();
}

class _MifoVideoPageState extends State<_MifoVideoPage> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _showFlash = false;

  // قاعدة ميفو فقط
  FirebaseDatabase? _db;
  String _uid = '';
  StreamSubscription<DatabaseEvent>? _likesSub;
  StreamSubscription<DatabaseEvent>? _commentsSub;
  int _likeCount = 0;
  bool _liked = false;
  int _commentCount = 0;
  bool _heartPop = false;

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

    _likesSub = db.ref('mivo_likes/${widget.videoId}').onValue.listen((e) {
      final raw = e.snapshot.value;
      final Map map = raw is Map ? raw : const {};
      if (!mounted) return;
      setState(() {
        _likeCount = map.length;
        _liked = map.containsKey(_uid);
      });
    });
    _commentsSub = db.ref('mivo_comments/${widget.videoId}').onValue.listen((e) {
      final raw = e.snapshot.value;
      if (!mounted) return;
      setState(() => _commentCount = raw is Map ? raw.length : 0);
    });

    // الفيديوهات الجديدة تحفظ مساره (videoKey)، ويُولَّد رابط مؤقت عند التشغيل
    final snap = await db.ref('mivo_videos/${widget.videoId}').get();
    final data = snap.value;
    if (!mounted) return;
    String? url;
    if (data is Map) {
      final key = data['videoKey'];
      final legacy = data['videoUrl'];
      if (key is String && key.isNotEmpty) {
        url = await BlompUploader.presignGet(key, expiresSeconds: 3600);
      } else if (legacy is String && legacy.isNotEmpty) {
        url = legacy;
      }
    }
    if (!mounted) return;
    if (url == null) {
      setState(() => _failed = true);
      return;
    }
    _initVideo(url);
  }

  void _initVideo(String url) {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url))
      ..setLooping(true);
    _controller = controller;
    controller.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.active) controller.play();
      _countView();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void didUpdateWidget(covariant _MifoVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready || oldWidget.active == widget.active) return;
    if (widget.active) {
      _controller?.play();
    } else {
      _controller?.pause();
    }
  }

  @override
  void dispose() {
    _likesSub?.cancel();
    _commentsSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  // يزيد عداد المشاهدات مرة عند بدء تشغيل الفيديو
  void _countView() {
    _db?.ref('mivo_views/${widget.videoId}').runTransaction((current) {
      final value = current is num ? current.toInt() : 0;
      return Transaction.success(value + 1);
    });
  }

  void _togglePlay() {
    final c = _controller;
    if (!_ready || c == null) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        c.play();
      }
      _showFlash = true;
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _showFlash = false);
    });
  }

  Future<void> _toggleLike() async {
    if (_uid.isEmpty || _db == null) return;
    // نبضة خفيفة للقلب ثم العودة لحجمه الطبيعي
    setState(() => _heartPop = true);
    Future.delayed(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _heartPop = false);
    });
    final ref = _db!.ref('mivo_likes/${widget.videoId}/$_uid');
    try {
      if (_liked) {
        await ref.remove();
        _syncLikeNotice(false);
      } else {
        await ref.set(true);
        _syncLikeNotice(true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تسجيل الإعجاب')),
        );
      }
    }
  }

  // إشعار صاحب الفيديو بالإعجاب: مفتاح ثابت لكل معجب، فلا تتكرر الإشعارات، ويُحذف عند إلغاء الإعجاب
  Future<void> _syncLikeNotice(bool on) async {
    final db = _db;
    if (db == null || _uid.isEmpty) return;
    try {
      final ownerSnap = await db.ref('mivo_videos/${widget.videoId}/ownerId').get();
      final owner = ownerSnap.value;
      if (owner is! String || owner.isEmpty || owner == _uid) return;
      final ref = db.ref('mivo_notifications/$owner/like_${widget.videoId}_$_uid');
      if (on) {
        await ref.set({
          'type': 'like',
          'fromUid': _uid,
          'videoId': widget.videoId,
          'time': ServerValue.timestamp,
          'read': false,
        });
      } else {
        await ref.remove();
      }
    } catch (_) {
      // الإشعار ثانوي: فشله لا يمنع الإعجاب نفسه
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return GestureDetector(
      onTap: _togglePlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && c != null)
            FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: c.value.size.width,
                height: c.value.size.height,
                child: VideoPlayer(c),
              ),
            )
          else if (_failed)
            const Center(
              child: Text(
                'تعذّر تشغيل الفيديو',
                style: TextStyle(color: Colors.white),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),

          // أيقونة تشغيل/إيقاف تظهر لحظة النقر ثم تختفي
          Center(
            child: AnimatedOpacity(
              opacity: _showFlash ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: Colors.black45,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  (c?.value.isPlaying ?? false)
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
          ),

          // تدرج خفيف أسفل الشاشة لوضوح بيانات الناشر
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 160,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
            ),
          ),

          // أزرار التفاعل على يمين الفيديو
          Positioned(
            right: 12,
            bottom: 96,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ActionButton(
                  icon: _liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  count: _likeCount,
                  pop: _heartPop,
                  onTap: _toggleLike,
                ),
                const SizedBox(height: 18),
                _ActionButton(
                  icon: Icons.mode_comment_outlined,
                  count: _commentCount,
                  onTap: () => MifoCommentsSheet.show(
                    context,
                    videoId: widget.videoId,
                  ),
                ),
              ],
            ),
          ),

          Positioned(
            left: 16,
            right: 80,
            bottom: 24,
            child: _PublisherRow(videoId: widget.videoId),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.count,
    required this.onTap,
    this.pop = false,
  });

  final IconData icon;
  final int count;
  final VoidCallback onTap;
  final bool pop;

  static String _format(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedScale(
            scale: pop ? 1.25 : 1,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Colors.black38,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 30),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _format(count),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

/// فتح فيديو من الشبكة كمنشور كامل في ميفو: تمرير عمودي وإعجاب وتعليقات.
class MifoFeedScreen extends StatefulWidget {
  const MifoFeedScreen({super.key, required this.videoId, this.highlightCommentId});

  final String videoId;
  // إذا وُجد: تفتح التعليقات مباشرة مع توهج التعليق المحدد
  final String? highlightCommentId;

  @override
  State<MifoFeedScreen> createState() => _MifoFeedScreenState();
}

class _MifoFeedScreenState extends State<MifoFeedScreen> {
  @override
  void initState() {
    super.initState();
    final commentId = widget.highlightCommentId;
    if (commentId != null && commentId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        MifoCommentsSheet.show(
          context,
          videoId: widget.videoId,
          highlightCommentId: commentId,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _MifoVideoPage(videoId: widget.videoId),
    );
  }
}

/// ناشر الفيديو: يُقرأ ownerId من mivo_videos ثم اسمه من mivo_users.
class _PublisherRow extends StatefulWidget {
  const _PublisherRow({required this.videoId});

  final String videoId;

  @override
  State<_PublisherRow> createState() => _PublisherRowState();
}

class _PublisherRowState extends State<_PublisherRow> {
  StreamSubscription<DatabaseEvent>? _sub;
  MivoProfile? _publisher;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  Future<void> _bind() async {
    await MivoFirebase.init();
    if (!mounted) return;
    _sub = MivoFirebase.db!
        .ref('mivo_videos/${widget.videoId}/ownerId')
        .onValue
        .listen((e) async {
      final owner = e.snapshot.value;
      if (owner is! String || owner.isEmpty) return;
      try {
        final profile = await MivoProfiles.fetch(owner);
        if (mounted) setState(() => _publisher = profile);
      } catch (_) {
        // بدون بيانات الناشر يظهر الفيديو دون اسم
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _publisher;
    if (p == null) return const SizedBox.shrink();
    return Row(
      children: [
        GestureDetector(
          onTap: () => openMifoProfile(context, p.uid),
          child: MivoAvatar(profile: p, radius: 22),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            p.shownName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
        ),
      ],
    );
  }
}
