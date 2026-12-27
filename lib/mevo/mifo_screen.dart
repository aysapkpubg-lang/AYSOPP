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

  Future<void> _onDestinationSelected(int i) async {
    // ترتيب الأزرار الآن: 0 حسابي، 1 الإشعارات، 2 نشر، 3 ميفو
    // زر النشر ليس تبويباً: يفتح شاشة النشر ويبقى التبويب الحالي كما هو
    if (i == 2) {
      mifoOpenProfiles.value++; // يوقف الفيديو خلف شاشة النشر
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MivoPublishScreen()),
      );
      mifoOpenProfiles.value--;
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
          ValueListenableBuilder<int>(
            valueListenable: mifoOpenProfiles,
            builder: (_, covered, __) =>
                _MifoFeed(active: _tab == 0 && covered == 0),
          ),
          // قسم الإشعارات: الإعجابات والتعليقات على فيديوهاتك
          const MivoNotificationsTab(),
          // قسم حسابي: صفحة حساب بأسلوب تيك توك
          const MifoProfileTab(),
        ],
      ),
      bottomNavigationBar: _MifoNavBar(
        // _tab: 0 ميفو، 1 الإشعارات، 2 حسابي
        selected: _tab == 0 ? 3 : (_tab == 1 ? 1 : 0),
        onSelected: _onDestinationSelected,
      ),
    );
  }
}

/// شريط سفلي نحيف بأسلوب تيك توك، بنفس ترتيب الأزرار السابق.
class _MifoNavBar extends StatelessWidget {
  const _MifoNavBar({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              _item(0, Icons.person_outline_rounded, Icons.person_rounded,
                  'حسابي'),
              _item(1, Icons.notifications_none_rounded,
                  Icons.notifications_rounded, 'الإشعارات'),
              _publishButton(),
              _item(3, Icons.home_outlined, Icons.home_rounded, 'ميفو'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int index, IconData icon, IconData activeIcon, String label) {
    final on = selected == index;
    final color = on ? Colors.white : Colors.white54;
    return Expanded(
      child: InkResponse(
        onTap: () => onSelected(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: on ? 1.12 : 1,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              child: Icon(on ? activeIcon : icon, color: color, size: 26),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _publishButton() {
    return Expanded(
      child: Semantics(
        button: true,
        label: 'نشر',
        child: InkResponse(
          onTap: () => onSelected(2),
          child: Center(
            child: Container(
              width: 48,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.add_rounded,
                  color: Colors.black, size: 24),
            ),
          ),
        ),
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
  int _page = 0;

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
      // يجهّز الفيديو التالي مسبقاً ليبدأ دون انتظار
      allowImplicitScrolling: true,
      onPageChanged: (i) => setState(() => _page = i),
      itemCount: ids.length,
      itemBuilder: (_, i) => _MifoVideoPage(
        key: ValueKey(ids[i]),
        videoId: ids[i],
        active: widget.active && i == _page,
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
  const _MifoVideoPage({super.key, required this.videoId, this.active = true});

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
  bool _paused = false;
  bool _viewCounted = false;
  String _caption = '';
  bool _captionOpen = false;
  // نقطة آخر نقرة مزدوجة وعدّادها، لرسم القلب الكبير مكانها
  Offset _heartAt = Offset.zero;
  int _hearts = 0;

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
    if (data is Map) {
      final title = (data['title'] ?? '').toString().trim();
      final description = (data['description'] ?? '').toString().trim();
      final rawTags = data['hashtags'];
      final tags = rawTags is List
          ? rawTags
              .whereType<String>()
              .map((t) => t.startsWith('#') ? t : '#$t')
              .where((t) => !description.contains(t))
              .join(' ')
          : '';
      setState(() => _caption =
          [title, description, tags].where((s) => s.isNotEmpty).join('\n'));
    }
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
      _playIfActive();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  // التشغيل وعدّ المشاهدة فقط للفيديو الظاهر، لا للمجهَّز مسبقاً
  void _playIfActive() {
    if (!_ready || !widget.active || _paused) return;
    _controller?.play();
    if (!_viewCounted) {
      _viewCounted = true;
      _countView();
    }
  }

  @override
  void didUpdateWidget(covariant _MifoVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      _paused = false;
      _playIfActive();
    } else if (_ready) {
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
    setState(() => _paused = !_paused);
    if (_paused) {
      c.pause();
    } else {
      _playIfActive();
    }
  }

  // نقرتان: قلب كبير وإعجاب (لا تلغي إعجاباً سابقاً)
  void _doubleTapLike() {
    if (_uid.isEmpty) return;
    setState(() => _hearts++);
    if (!_liked) _toggleLike();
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
    const shadow = [Shadow(color: Colors.black87, blurRadius: 8)];
    return GestureDetector(
      onTap: _togglePlay,
      onDoubleTapDown: (d) => _heartAt = d.localPosition,
      onDoubleTap: _doubleTapLike,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ظهور تدريجي للفيديو بدل القفزة المفاجئة
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            child: _ready && c != null
                ? FittedBox(
                    key: const ValueKey('video'),
                    // الطولي يملأ الشاشة، والعرضي يظهر كاملاً
                    fit: c.value.aspectRatio < 0.7
                        ? BoxFit.cover
                        : BoxFit.contain,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: c.value.size.width,
                      height: c.value.size.height,
                      child: VideoPlayer(c),
                    ),
                  )
                : Center(
                    key: ValueKey(_failed),
                    child: _failed
                        ? const Text('تعذّر تشغيل الفيديو',
                            style: TextStyle(color: Colors.white))
                        : const CircularProgressIndicator(
                            color: Colors.white70, strokeWidth: 2),
                  ),
          ),

          // تدرج خفيف أسفل الشاشة لوضوح بيانات الناشر
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 220,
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

          // أيقونة التشغيل تبقى ظاهرة ما دام الفيديو متوقفاً
          IgnorePointer(
            child: Center(
              child: AnimatedOpacity(
                opacity: _paused ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: AnimatedScale(
                  scale: _paused ? 1 : 1.5,
                  duration: const Duration(milliseconds: 150),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white70, size: 84, shadows: shadow),
                ),
              ),
            ),
          ),

          // القلب الكبير عند النقر المزدوج
          if (_hearts > 0)
            Positioned(
              left: _heartAt.dx - 55,
              top: _heartAt.dy - 55,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(_hearts),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  builder: (_, t, __) => Opacity(
                    opacity: t < 0.65 ? 1 : ((1 - t) / 0.35).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, -40 * t * t),
                      child: Transform.scale(
                        scale: Curves.easeOutBack
                            .transform((t * 2.5).clamp(0.0, 1.0)),
                        child: const Icon(Icons.favorite_rounded,
                            color: Color(0xFFFF2D55),
                            size: 110,
                            shadows: shadow),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // أزرار التفاعل على يسار الفيديو، وصورة صاحبه فوقها
          Positioned(
            left: 10,
            bottom: 36,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PublisherRow(videoId: widget.videoId, avatarOnly: true),
                const SizedBox(height: 20),
                _ActionButton(
                  icon: Icons.favorite_rounded,
                  color: _liked ? const Color(0xFFFF2D55) : Colors.white,
                  label: 'إعجاب',
                  count: _likeCount,
                  pop: _heartPop,
                  onTap: _toggleLike,
                ),
                const SizedBox(height: 20),
                _ActionButton(
                  icon: Icons.mode_comment_rounded,
                  label: 'التعليقات',
                  count: _commentCount,
                  onTap: () => MifoCommentsSheet.show(
                    context,
                    videoId: widget.videoId,
                  ),
                ),
              ],
            ),
          ),

          // الاسم ثم العنوان، محاذاة لليمين بعيداً عن الأزرار
          Positioned(
            left: 76,
            right: 14,
            bottom: 22,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PublisherRow(videoId: widget.videoId),
                  if (_caption.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _captionOpen = !_captionOpen),
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        alignment: Alignment.bottomRight,
                        child: Text(
                          _caption,
                          maxLines: _captionOpen ? 10 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                            shadows: shadow,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // شريط تقدم نحيف قابل للسحب أسفل الفيديو
          if (_ready && c != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: true,
                padding: const EdgeInsets.only(top: 12),
                colors: const VideoProgressColors(
                  playedColor: Colors.white,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
    this.color = Colors.white,
    this.pop = false,
  });

  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;
  final Color color;
  final bool pop;

  static String _format(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Colors.black87, blurRadius: 8)];
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 52,
          child: Column(
            children: [
              AnimatedScale(
                scale: pop ? 1.3 : 1,
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutBack,
                child: Icon(icon, color: color, size: 36, shadows: shadow),
              ),
              const SizedBox(height: 4),
              Text(
                _format(count),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  shadows: shadow,
                ),
              ),
            ],
          ),
        ),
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

/// ناشر الفيديو: يُقرأ ownerId من mivo_videos ثم بياناته من ميفو.
/// مع [avatarOnly] تظهر صورته فقط، وإلا اسمه فقط.
class _PublisherRow extends StatefulWidget {
  const _PublisherRow({required this.videoId, this.avatarOnly = false});

  final String videoId;
  final bool avatarOnly;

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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openMifoProfile(context, p.uid),
      child: widget.avatarOnly
          ? Container(
              padding: const EdgeInsets.all(1.5),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: MivoAvatar(profile: p, radius: 23),
            )
          : Text(
              p.shownName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
                shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
              ),
            ),
    );
  }
}
