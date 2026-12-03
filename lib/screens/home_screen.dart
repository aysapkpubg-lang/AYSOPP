import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'presence.dart';
import 'skeleton.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
import 'message_cleanup.dart';
import 'groups.dart';
import 'explore_groups_screen.dart';
import 'chat_text_scale.dart';
import 'social_actions.dart';
import 'user_widgets.dart';
import 'unread.dart';
import 'notifications_screen.dart';
import 'verified_badge.dart';
import 'push.dart';
import 'drafts.dart';
import '../services/update_service.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final String myUid = FirebaseAuth.instance.currentUser!.uid;

  late final Stream<DatabaseEvent> _chatsStream =
      FirebaseDatabase.instance.ref('user_chats/$myUid').onValue;
  // تثبيت الأدمن (لكل المستخدمين)
  late final Stream<DatabaseEvent> _pinnedStream =
      FirebaseDatabase.instance.ref('pinned_groups').onValue;
  // تثبيت شخصي للجروبات والدردشات (لي فقط)
  late final Stream<DatabaseEvent> _myPinsStream =
      FirebaseDatabase.instance.ref('user_pins/$myUid').onValue;
  late final Stream<DatabaseEvent> _myChatPinsStream =
      FirebaseDatabase.instance.ref('user_chat_pins/$myUid').onValue;
  late final Stream<DatabaseEvent> _myGroupsStream =
      FirebaseDatabase.instance.ref('user_groups/$myUid').onValue;
  // المحادثة المؤرشفة (إعداد شخصي)
  Set<String> _archivedIds = {};
  StreamSubscription<DatabaseEvent>? _prefsSub;
  // مسودات المحادثات والجروبات: معرّف ← النص (تظهر في القائمة)
  Map<String, String> _drafts = {};
  StreamSubscription<DatabaseEvent>? _draftsSub;

  // شريط التحديث: يظهر عند وجود إصدار أحدث (التحديث الإجباري يعرضه النافذة نفسها)
  UpdateInfo? _update;
  bool _updateHidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    UpdateService.check().then((info) {
      if (mounted) setState(() => _update = info);
    });
    _draftsSub = draftsRefFor(myUid).onValue.listen((e) {
      if (mounted) setState(() => _drafts = draftsFrom(e.snapshot.value));
    }, onError: (_) {});
    _prefsSub = FirebaseDatabase.instance
        .ref('user_chat_prefs/$myUid')
        .onValue
        .listen((e) {
      final v = e.snapshot.value;
      final ids = <String>{};
      if (v is Map) {
        v.forEach((k, val) {
          if (val is Map && val['archived'] == true) ids.add('$k');
        });
      }
      if (mounted) setState(() => _archivedIds = ids);
    });
    Presence.start();
    Push.register();
    // حفظ قوائم الرئيسية محلياً لتظهر فوراً
    for (final p in [
      'user_chats/$myUid',
      'user_groups/$myUid',
      'user_pins/$myUid',
      'user_chat_pins/$myUid',
      'pinned_groups',
    ]) {
      FirebaseDatabase.instance.ref(p).keepSynced(true);
    }
    // حذف الرسائل المنتهية عند فتح التطبيق
    MessageCleanup.run();
    // إصلاح فهرس أرقام جروباتي القديمة حتى تظهر بالبحث
    healOwnedGroupCodes();
  }

  @override
  void dispose() {
    _prefsSub?.cancel();
    _draftsSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // وعند العودة للتطبيق من الخلفية
    if (state == AppLifecycleState.resumed) {
      MessageCleanup.run();
    }
  }

  // جروب عادي: يظهر في «جروباتي» ويجده الآخرون بالبحث
  Future<void> _createGroup() async {
    final ok = await showGroupEditor(context);
    if (ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم إنشاء الجروب')));
    }
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 14,
            decoration: BoxDecoration(
              color: const Color(0xFF4D9BE6),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8AB4F8),
            ),
          ),
        ],
      ),
    );
  }

  // سطر دردشة خاصة: ضغطة مطوّلة للتثبيت الشخصي أو الحذف
  Widget _chatTile(String chatId, String uid, [Object? updatedAt]) {
    return UserLive(
      key: ValueKey('chat$chatId'),
      uid: uid,
      builder: (context, u) => PresenceLive(
        uid: uid,
        builder: (context, pres) {
          final online = isOnline(pres);
          final hint = Theme.of(context).hintColor;
          final bg = Theme.of(context).scaffoldBackgroundColor;
          final when = MessageCleanup.sentTime(updatedAt);
          return ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            // الضغط على الصورة يفتح الملف الشخصي، والنقطة الخضراء للمتصل فقط
            leading: Stack(
              children: [
                UserAvatar(user: u, radius: 26),
                if (online)
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2ECC71),
                        shape: BoxShape.circle,
                        border: Border.all(color: bg, width: 2.5),
                      ),
                    ),
                  ),
              ],
            ),
            title: NameWithBadge(
              name: u.shownName,
              verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  if (u.username.isNotEmpty) ...[
                    Flexible(
                      child: UsernameText(
                        username: u.username,
                        style: TextStyle(fontSize: 12.5, color: hint),
                      ),
                    ),
                    Text('  ·  ', style: TextStyle(fontSize: 12.5, color: hint)),
                  ],
                  Flexible(
                    child: _drafts[chatId]?.trim().isNotEmpty == true
                        ? draftLine(_drafts[chatId]!)
                        : Text(
                      presenceText(pres),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: online ? const Color(0xFF2ECC71) : hint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            onTap: () => Navigator.push(
              context,
              sharedAxisRoute(
                ChatScreen(otherUid: uid, otherName: u.shownName),
              ),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (when.isNotEmpty)
                  Text(when, style: TextStyle(fontSize: 11.5, color: hint)),
                const SizedBox(height: 4),
                UnreadBadge(id: 'c:$chatId'),
              ],
            ),
            onLongPress: () => showPersonalPinSheet(
              context,
              isChat: true,
              id: chatId,
              deleteChatWith: uid,
            ),
          );
        },
      ),
    );
  }

  // الترتيب: مثبّت من الإدارة، ثم مثبّتاتي (جروبات ودردشات)، ثم جروباتي، ثم المحادثات
  Widget _body() {
    return StreamBuilder<DatabaseEvent>(
      stream: _pinnedStream,
      builder: (context, pinnedSnap) => StreamBuilder<DatabaseEvent>(
        stream: _myPinsStream,
        builder: (context, myPinsSnap) => StreamBuilder<DatabaseEvent>(
          stream: _myChatPinsStream,
          builder: (context, myChatPinsSnap) => StreamBuilder<DatabaseEvent>(
            stream: _myGroupsStream,
            builder: (context, mineSnap) => StreamBuilder<DatabaseEvent>(
              stream: _chatsStream,
              builder: (context, chatsSnap) {
                if (!chatsSnap.hasData) {
                  return const SkeletonList();
                }

                List<String> ids(Object? v) => v is Map
                    ? (v.keys.map((k) => k as String).toList()..sort())
                    : <String>[];

                final adminPinned = ids(pinnedSnap.data?.snapshot.value);
                final mineIds = ids(mineSnap.data?.snapshot.value);

                // التثبيت الشخصي للجروبات يظهر فقط للجروبات التي أنا عضو فيها
                final groupPins = ids(myPinsSnap.data?.snapshot.value)
                    .where((g) =>
                        mineIds.contains(g) && !adminPinned.contains(g))
                    .toList();
                final mine = mineIds
                    .where((g) =>
                        !adminPinned.contains(g) && !groupPins.contains(g))
                    .toList();

                // الدردشات الخاصة (المفتاح = معرّف الدردشة)
                final raw = chatsSnap.data!.snapshot.value;
                final entries = raw is Map
                    ? raw.entries
                        .where((e) =>
                            e.value is Map &&
                            (e.value as Map)['with'] != null)
                        .map((e) => MapEntry(
                              e.key as String,
                              Map<String, dynamic>.from(e.value as Map),
                            ))
                        .toList()
                    : <MapEntry<String, Map<String, dynamic>>>[];
                entries.sort((a, b) =>
                    ((b.value['updatedAt'] ?? 0) as int)
                        .compareTo((a.value['updatedAt'] ?? 0) as int));

                final chatPinIds =
                    ids(myChatPinsSnap.data?.snapshot.value).toSet();
                final archivedChats = entries
                    .where((e) => _archivedIds.contains(e.key))
                    .toList();
                final pinnedChats = entries
                    .where((e) =>
                        chatPinIds.contains(e.key) &&
                        !_archivedIds.contains(e.key))
                    .toList();
                final chats = entries
                    .where((e) =>
                        !chatPinIds.contains(e.key) &&
                        !_archivedIds.contains(e.key))
                    .toList();

                if (adminPinned.isEmpty &&
                    groupPins.isEmpty &&
                    pinnedChats.isEmpty &&
                    mine.isEmpty &&
                    chats.isEmpty &&
                    archivedChats.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 104,
                            height: 104,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [Color(0xFF4D9BE6), Color(0xFF1E5A99)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF2F7FD1)
                                      .withOpacity(0.35),
                                  blurRadius: 28,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.forum_rounded,
                                size: 48, color: Colors.white),
                          ),
                          const SizedBox(height: 22),
                          const Text(
                            'لا توجد محادثات بعد',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'ابحث عن أصدقائك أو انضم إلى جروب لتبدأ',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).hintColor),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 22, vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.search_rounded),
                            label: const Text('ابدأ محادثة'),
                            onPressed: () => Navigator.push(
                              context,
                              fadeScaleRoute(const NewChatScreen()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    if (adminPinned.isNotEmpty) ...[
                      _sectionTitle('مثبّت من الإدارة'),
                      for (final g in adminPinned)
                        GroupLiveTile(key: ValueKey('a$g'), gid: g),
                    ],
                    if (groupPins.isNotEmpty || pinnedChats.isNotEmpty) ...[
                      _sectionTitle('مثبّتاتي'),
                      for (final g in groupPins)
                        GroupLiveTile(key: ValueKey('p$g'), gid: g),
                      for (final c in pinnedChats)
                        _chatTile(c.key, '${c.value['with']}', c.value['updatedAt']),
                    ],
                    if (mine.isNotEmpty) ...[
                      _sectionTitle('جروباتي'),
                      for (final g in mine)
                        GroupLiveTile(key: ValueKey('m$g'), gid: g),
                    ],
                    if (chats.isNotEmpty) ...[
                      _sectionTitle('المحادثات الخاصة'),
                      for (final c in chats) _chatTile(c.key, '${c.value['with']}', c.value['updatedAt']),
                    ],
                    if (archivedChats.isNotEmpty)
                      ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text('المؤرشفة (${archivedChats.length})'),
                        children: [
                          for (final c in archivedChats)
                            _chatTile(c.key, '${c.value['with']}', c.value['updatedAt']),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // قسم الإشعارات: ثابت أعلى الشاشة فوق الجروبات وكل شيء، ولا يمكن حذفه ولا إخفاؤه
  Widget _noticesTile() {
    return ValueListenableBuilder<int>(
      valueListenable: Notices.unread,
      builder: (context, n, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0xFF16508A), Color(0xFF0B2A4A)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.push(
              context,
              sharedAxisRoute(const NotificationsScreen()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.notifications_active_rounded,
                        color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الإشعارات',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'المتابعون وتنبيهات وإعلانات الإدارة',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  if (n > 0)
                    Container(
                      constraints:
                          const BoxConstraints(minWidth: 24, minHeight: 24),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFE2C55),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          unreadLabel(n),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    )
                  else
                    const Icon(Icons.chevron_left_rounded,
                        color: Colors.white70),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // شريط التحديث: يظهر فوق الإشعارات عند وجود إصدار أحدث
  Widget _updateBar() {
    final info = _update;
    if (info == null || _updateHidden) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF2F7FD1), Color(0xFF1E5A99)],
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            final uri = Uri.tryParse(info.updateUrl);
            if (uri != null) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.system_update_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'يوجد إصدار جديد ${info.latestVersion}، اضغط للتحديث',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إخفاء',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => setState(() => _updateHidden = true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // شريط بحث يفتح شاشة البحث عن مستخدم أو جروب
  Widget _searchBar() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hint = Theme.of(context).hintColor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Material(
        color: dark
            ? Colors.white.withOpacity(0.07)
            : Colors.black.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            fadeScaleRoute(const NewChatScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: hint, size: 22),
                const SizedBox(width: 10),
                Text(
                  'ابحث عن مستخدم أو جروب',
                  style: TextStyle(fontSize: 14, color: hint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _buildScaffold();

  Widget _buildScaffold() {
    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        title: const Text(
          'المحادثات',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        // أيقونة البريد في الزاوية المقابلة لزر تسجيل الخروج
        actions: [
          // قائمة الخيارات
          PopupMenuButton<String>(
            tooltip: 'خيارات',
            icon: const Icon(Icons.more_vert_rounded),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (v) {
              if (v == 'new_group') _createGroup();
              if (v == 'explore_groups') {
                Navigator.push(
                  context,
                  sharedAxisRoute(const ExploreGroupsScreen()),
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'explore_groups',
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(Icons.travel_explore_rounded),
                    SizedBox(width: 10),
                    Text('استكشاف الجروبات'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'new_group',
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(Icons.group_add_rounded),
                    SizedBox(width: 10),
                    Text('إنشاء جروب'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'محادثة جديدة',
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: () => Navigator.push(
          context,
          fadeScaleRoute(const NewChatScreen()),
        ),
        child: const Icon(Icons.add_comment_rounded),
      ),
      body: Column(
        children: [
          _searchBar(),
          _updateBar(),
          _noticesTile(),
          Expanded(child: ChatTextScaleScope(child: _body())),
        ],
      ),
    );
  }
}
