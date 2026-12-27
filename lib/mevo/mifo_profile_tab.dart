import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'package:video_player/video_player.dart';

import '../mivo/blomp_uploader.dart';
import '../mivo/mivo_account_info.dart';
import '../mivo/mivo_profile_service.dart';
import '../mivo/mivo_firebase.dart';
import '../screens/last_system.dart';
import '../screens/system_gate.dart';
import '../screens/motion.dart';
import 'mifo_screen.dart' show MifoFeedScreen;
import 'mifo_settings_screen.dart';

/// ثيم أسود وأبيض فقط، يُطبَّق على الشاشات المفتوحة من ميفو.
ThemeData mifoBlackWhiteTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.dark(
      primary: Colors.white,
      onPrimary: Colors.black,
      secondary: Colors.white,
      onSecondary: Colors.black,
      surface: Colors.black,
      onSurface: Colors.white,
      onSurfaceVariant: Colors.white70,
    ),
    scaffoldBackgroundColor: Colors.black,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Colors.white,
    ),
  );
}

/// قائمة ميفو (الشرطات الثلاث): الإعدادات والتبديل إلى الدردشات.
void _showMifoMenu(BuildContext context) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق القائمة',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (_, animation, __, child) => SlideTransition(
      position: Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero)
          .animate(CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      )),
      child: child,
    ),
    pageBuilder: (sheetContext, _, __) => Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        // السحب لليسار يغلق القائمة
        onHorizontalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -200) {
            Navigator.pop(sheetContext);
          }
        },
        child: Material(
          color: const Color(0xFF0E0E0E),
          borderRadius:
              const BorderRadius.horizontal(right: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: (MediaQuery.of(sheetContext).size.width * 0.75)
                .clamp(0.0, 320.0)
                .toDouble(),
            height: double.infinity,
            child: SafeArea(
              right: false,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    ListTile(
                      leading: const Icon(Icons.settings_outlined,
                          color: Colors.white),
                      title: const Text('الإعدادات',
                          style: TextStyle(color: Colors.white)),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        Navigator.of(context).push(
                            sharedAxisRoute(const MifoSettingsScreen()));
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.chat_bubble_outline_rounded,
                          color: Colors.white),
                      title: const Text('الدردشات',
                          style: TextStyle(color: Colors.white)),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        switchSystem(LastSystem.chats);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// عدد صفحات الحساب العامة المفتوحة، ليتوقف الفيديو خلفها.
final ValueNotifier<int> mifoOpenProfiles = ValueNotifier<int>(0);

/// يفتح صفحة الحساب العامة في ميفو.
void openMifoProfile(BuildContext context, String uid) {
  Navigator.of(context).push(sharedAxisRoute(Theme(
    data: mifoBlackWhiteTheme(),
    child: MifoPublicProfileScreen(uid: uid),
  )));
}

/// حساب مستخدم ميفو كما يراه الآخرون: بلا إعدادات ولا تعديل.
class MifoPublicProfileScreen extends StatefulWidget {
  const MifoPublicProfileScreen({super.key, required this.uid});

  final String uid;

  @override
  State<MifoPublicProfileScreen> createState() =>
      _MifoPublicProfileScreenState();
}

class _MifoPublicProfileScreenState extends State<MifoPublicProfileScreen> {
  @override
  void initState() {
    super.initState();
    mifoOpenProfiles.value++;
  }

  @override
  void dispose() {
    mifoOpenProfiles.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: DefaultTabController(
        length: 1,
        child: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            const SliverAppBar(
              backgroundColor: Colors.black,
              surfaceTintColor: Colors.transparent,
              pinned: true,
              elevation: 0,
              centerTitle: true,
              title: Text(
                'الملف الشخصي',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: MivoAccountInfo(uid: widget.uid),
            ),
            _tabsHeader(),
          ],
          body: TabBarView(
            children: [_VideosGrid(uid: widget.uid)],
          ),
        ),
      ),
    );
  }
}

/// تبويب "حسابي" داخل ميفو.
/// يعتمد على حساب ميفو نفسه (مشروع aysopp-fc492)، ولا يستخدم حساب الدردشات.
class MifoProfileTab extends StatelessWidget {
  const MifoProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FirebaseAuth>(
      future: MivoFirebase.auth,
      builder: (context, snap) {
        final uid = snap.data?.currentUser?.uid;
        if (uid == null) {
          return const ColoredBox(color: Colors.black);
        }
        MivoProfileService.syncPublicProfileOnce(uid);
        return _MivoProfileBody(uid: uid);
      },
    );
  }
}

class _MivoProfileBody extends StatelessWidget {
  const _MivoProfileBody({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    // زر القائمة على اليسار مهما كان اتجاه التطبيق
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final menuButton = Builder(
      builder: (buttonContext) => IconButton(
        tooltip: 'القائمة',
        icon: const Icon(Icons.menu_rounded, color: Colors.white),
        onPressed: () => _showMifoMenu(buttonContext),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: DefaultTabController(
        length: 1,
        child: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverAppBar(
              backgroundColor: Colors.black,
              surfaceTintColor: Colors.transparent,
              pinned: true,
              elevation: 0,
              centerTitle: true,
              title: const Text(
                'حسابي',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              automaticallyImplyLeading: false,
              leading: isRtl ? null : menuButton,
              actions: isRtl ? [menuButton] : null,
            ),
            SliverToBoxAdapter(
              child: MivoAccountInfo(uid: uid),
            ),
            _tabsHeader(),
          ],
          body: TabBarView(
            children: [_VideosGrid(uid: uid)],
          ),
        ),
      ),
    );
  }
}

SliverPersistentHeader _tabsHeader() {
  return SliverPersistentHeader(
    pinned: true,
    delegate: _TabBarDelegate(
      const TabBar(
        indicatorColor: Colors.white,
        indicatorWeight: 2,
        dividerColor: Colors.white12,
        tabs: [Tab(icon: Icon(Icons.grid_on_rounded))],
      ),
    ),
  );
}

/// شبكة فيديوهات الحساب من قاعدة بيانات ميفو، مع عدد مشاهدة كل فيديو.
class _VideosGrid extends StatelessWidget {
  const _VideosGrid({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FirebaseDatabase>(
      future: MivoFirebase.database,
      builder: (context, dbSnap) {
        if (!dbSnap.hasData) return const SizedBox.shrink();
        return StreamBuilder<DatabaseEvent>(
          stream: dbSnap.data!.ref('mivo_user_videos/$uid').onValue,
          builder: (context, snap) {
            final raw = snap.data?.snapshot.value;
            final ids = <String>[];
            if (raw is Map) {
              for (final key in raw.keys) {
                ids.add(key.toString());
              }
            }
            if (ids.isEmpty) return const _EmptyVideosGrid();
            // الأحدث أولاً: مفاتيح push مرتبة زمنياً
            ids.sort((a, b) => b.compareTo(a));
            return GridView.builder(
              padding: const EdgeInsets.all(2),
              physics: const ClampingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 2,
                mainAxisSpacing: 2,
                childAspectRatio: 0.75,
              ),
              itemCount: ids.length,
              itemBuilder: (_, i) => ClipRRect(
                key: ValueKey(ids[i]),
                borderRadius: BorderRadius.circular(6),
                child: _VideoTile(videoId: ids[i]),
              ),
            );
          },
        );
      },
    );
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.videoId});

  final String videoId;

  static String _format(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FirebaseDatabase>(
      future: MivoFirebase.database,
      builder: (context, dbSnap) {
        if (!dbSnap.hasData) return const SizedBox.shrink();
        return StreamBuilder<DatabaseEvent>(
          stream: dbSnap.data!.ref('mivo_views/$videoId').onValue,
          builder: (context, snap) {
            final raw = snap.data?.snapshot.value;
            final views = raw is num ? raw.toInt() : 0;
            return GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                    sharedAxisRoute(MifoFeedScreen(videoId: videoId)));
              },
              child: Container(
                color: Colors.white10,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child: _VideoCover(videoId: videoId),
                    ),
                    // تدرج داكن خفيف أسفل الخانة ليبقى عدد المشاهدات واضحاً
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 40,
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
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.visibility_outlined,
                              color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            _format(views),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// غلاف الفيديو: إطار من لحظة عشوائية محفوظة عند النشر (coverMs)، بلا صوت.
class _VideoCover extends StatefulWidget {
  const _VideoCover({required this.videoId});

  final String videoId;

  @override
  State<_VideoCover> createState() => _VideoCoverState();
}

class _VideoCoverState extends State<_VideoCover> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await MivoFirebase.init();
      final snap =
          await MivoFirebase.db!.ref('mivo_videos/${widget.videoId}').get();
      final data = snap.value;
      if (data is! Map) return;
      final key = data['videoKey'];
      if (key is! String || key.isEmpty) return;
      final coverMs =
          data['coverMs'] is num ? (data['coverMs'] as num).toInt() : 0;

      final url = await BlompUploader.presignGet(key, expiresSeconds: 3600);
      if (!mounted) return;
      final controller = VideoPlayerController.networkUrl(Uri.parse(url));
      _controller = controller;
      await controller.initialize();
      await controller.setVolume(0);
      await controller.seekTo(Duration(milliseconds: coverMs));
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (_) {
      // بلا غلاف تبقى أيقونة التشغيل الافتراضية
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ظهور تدريجي للغلاف بعد تحميله
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _cover(),
    );
  }

  Widget _cover() {
    final c = _controller;
    if (!_ready || c == null) {
      return const Center(
        child: Icon(Icons.play_circle_outline_rounded,
            color: Colors.white38, size: 32),
      );
    }
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: c.value.size.width,
          height: c.value.size.height,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}

/// غلاف الفيديو نفسه لاستخدامه من شاشات أخرى في ميفو (مثل الإشعارات)
class MivoVideoCover extends StatelessWidget {
  const MivoVideoCover({super.key, required this.videoId});

  final String videoId;

  @override
  Widget build(BuildContext context) => _VideoCover(videoId: videoId);
}

/// حالة فارغة للشبكة حتى يرفع الحساب فيديوهات
class _EmptyVideosGrid extends StatelessWidget {
  const _EmptyVideosGrid();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const ClampingScrollPhysics(),
      children: const [
        SizedBox(height: 56),
        Center(
          child: Icon(Icons.video_library_outlined,
              size: 56, color: Colors.white38),
        ),
        SizedBox(height: 12),
        Center(
          child: Text(
            'لا توجد فيديوهات بعد',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ),
      ],
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  _TabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return ColoredBox(color: Colors.black, child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) => false;
}
