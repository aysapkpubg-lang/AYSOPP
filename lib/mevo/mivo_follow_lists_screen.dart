import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../mivo/mivo_account_info.dart';
import '../mivo/mivo_firebase.dart';
import '../mivo/mivo_follows.dart';
import '../mivo/mivo_privacy.dart';
import '../screens/motion.dart';
import 'mifo_profile_tab.dart';

/// يفتح قوائم المتابعة. [initialTab]: 0 يتابع، 1 متابِعون، 2 أصدقاء.
void openMivoFollowLists(BuildContext context, String uid,
    {int initialTab = 0}) {
  Navigator.of(context).push(sharedAxisRoute(Theme(
    data: mifoBlackWhiteTheme(),
    child: MivoFollowListsScreen(uid: uid, initialTab: initialTab),
  )));
}

class MivoFollowListsScreen extends StatefulWidget {
  const MivoFollowListsScreen({
    super.key,
    required this.uid,
    this.initialTab = 0,
  });

  final String uid;
  final int initialTab;

  @override
  State<MivoFollowListsScreen> createState() => _MivoFollowListsScreenState();
}

class _MivoFollowListsScreenState extends State<MivoFollowListsScreen> {
  late final Stream<DatabaseEvent> _following =
      MivoFirebase.db!.ref('mivo_following/${widget.uid}').onValue;
  late final Stream<DatabaseEvent> _followers =
      MivoFirebase.db!.ref('mivo_followers/${widget.uid}').onValue;
  late final Stream<MivoPrivacy> _privacy = MivoPrivacy.watch(widget.uid);

  @override
  Widget build(BuildContext context) {
    // تبويب الأصدقاء لصاحب الحساب فقط
    final mine = widget.uid == MivoFollows.me;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StreamBuilder<DatabaseEvent>(
        stream: _following,
        builder: (context, a) => StreamBuilder<DatabaseEvent>(
          stream: _followers,
          builder: (context, b) {
            final following = a.hasData
                ? MivoFollows.keysOf(a.data!.snapshot.value)
                : (a.hasError ? <String>{} : null);
            final followers = b.hasData
                ? MivoFollows.keysOf(b.data!.snapshot.value)
                : (b.hasError ? <String>{} : null);
            final friends = following != null && followers != null
                ? following.intersection(followers)
                : null;
            String count(Set<String>? s) => s == null ? '' : ' ${s.length}';
            return StreamBuilder<MivoPrivacy>(
              stream: _privacy,
              builder: (context, c) {
                final p =
                    c.data ?? (c.hasError ? const MivoPrivacy() : null);
                // القائمة المخفية لا تظهر لغير المالك
                final showFollowing =
                    mine || (p != null && !p.hideFollowing);
                final showFollowers =
                    mine || (p != null && !p.hideFollowers);
                final tabs = <Tab>[
                  if (showFollowing) Tab(text: 'يتابع${count(following)}'),
                  if (showFollowers) Tab(text: 'متابِعون${count(followers)}'),
                  if (mine) Tab(text: 'أصدقاء${count(friends)}'),
                ];
                final pages = <Widget>[
                  if (showFollowing)
                    _UserList(uids: following, empty: 'لا يتابع أحداً بعد'),
                  if (showFollowers)
                    _UserList(
                      uids: followers,
                      empty: 'لا يوجد متابعون بعد',
                      removable: mine,
                    ),
                  if (mine)
                    _UserList(uids: friends, empty: 'لا يوجد أصدقاء بعد'),
                ];
                final appBar = AppBar(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  bottom: tabs.isEmpty
                      ? null
                      : TabBar(
                          indicatorColor: Colors.white,
                          dividerColor: Colors.white12,
                          labelColor: Colors.white,
                          unselectedLabelColor: Colors.white54,
                          tabs: tabs,
                        ),
                );
                if (tabs.isEmpty) {
                  return Scaffold(
                    backgroundColor: Colors.black,
                    appBar: appBar,
                    body: Center(
                      child: p == null
                          ? const CircularProgressIndicator(
                              color: Colors.white)
                          : const Text('أخفى صاحب الحساب هذه القوائم',
                              style: TextStyle(color: Colors.white70)),
                    ),
                  );
                }
                return DefaultTabController(
                  key: ValueKey('$showFollowing$showFollowers'),
                  length: tabs.length,
                  initialIndex: (showFollowing ? widget.initialTab : 0)
                      .clamp(0, tabs.length - 1)
                      .toInt(),
                  child: Scaffold(
                    backgroundColor: Colors.black,
                    appBar: appBar,
                    body: TabBarView(children: pages),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _UserList extends StatelessWidget {
  const _UserList({
    required this.uids,
    required this.empty,
    this.removable = false,
  });

  final Set<String>? uids;
  final String empty;
  final bool removable;

  @override
  Widget build(BuildContext context) {
    final ids = uids?.toList();
    if (ids == null) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (ids.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.group_outlined, size: 56, color: Colors.white38),
            const SizedBox(height: 12),
            Text(empty,
                style: const TextStyle(color: Colors.white70, fontSize: 15)),
          ],
        ),
      );
    }
    return ListView.builder(
      itemCount: ids.length,
      itemBuilder: (_, i) => _UserRow(
        key: ValueKey(ids[i]),
        uid: ids[i],
        removable: removable,
      ),
    );
  }
}

class _UserRow extends StatefulWidget {
  const _UserRow({super.key, required this.uid, required this.removable});

  final String uid;
  final bool removable;

  @override
  State<_UserRow> createState() => _UserRowState();
}

class _UserRowState extends State<_UserRow> {
  late final Future<MivoProfile> _profile = MivoProfiles.fetch(widget.uid);

  Future<void> _remove() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await MivoFollows.removeFollower(widget.uid);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذر إزالة المتابع')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MivoProfile>(
      future: _profile,
      builder: (context, snap) {
        final p = snap.data;
        final name = p == null || p.shownName.isEmpty ? 'مستخدم' : p.shownName;
        return ListTile(
          onTap: () => openMifoProfile(context, widget.uid),
          leading: MivoAvatar(profile: p, radius: 24),
          title: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w800)),
          subtitle: p == null || p.username.isEmpty
              ? null
              : Text('@${p.username}',
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MivoFollowButton(uid: widget.uid),
              if (widget.removable)
                IconButton(
                  tooltip: 'إزالة المتابع',
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white38, size: 20),
                  onPressed: _remove,
                ),
            ],
          ),
        );
      },
    );
  }
}
