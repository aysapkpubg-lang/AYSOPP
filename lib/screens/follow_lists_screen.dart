import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// قوائم المتابعة: المتابعون، ومن يتابعهم المستخدم، والأصدقاء (متابعة متبادلة)
/// initialTab: 0 = المتابعون، 1 = يتابع، 2 = الأصدقاء
class FollowListsScreen extends StatelessWidget {
  final String uid;
  final int initialTab;

  const FollowListsScreen({super.key, required this.uid, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        initialIndex: initialTab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('المتابعة'),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'المتابعون'),
                Tab(text: 'يتابع'),
                Tab(text: 'الأصدقاء'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _UidList(
                path: 'followers/$uid',
                emptyText: 'لا يوجد متابعون بعد',
              ),
              _UidList(
                path: 'following/$uid',
                emptyText: 'لا يتابع أحداً بعد',
              ),
              _FriendsList(uid: uid),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _userTile(BuildContext context, String uid) {
  return UserLive(
    key: ValueKey(uid),
    uid: uid,
    builder: (context, u) => ListTile(
      leading: UserAvatar(user: u, openProfileOnTap: false),
      title: NameWithBadge(
        name: u.shownName,
        verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
        style: const TextStyle(fontSize: 16),
      ),
      subtitle: UsernameText(username: u.username),
      onTap: () => openUserProfile(context, uid),
    ),
  );
}

List<String> _uidsOf(DatabaseEvent e) {
  final raw = e.snapshot.value;
  return raw is Map ? (raw.keys.map((k) => '$k').toList()..sort()) : <String>[];
}

const _hiddenText = 'هذه القائمة مخفية';

class _UidList extends StatefulWidget {
  final String path;
  final String emptyText;

  const _UidList({required this.path, required this.emptyText});

  @override
  State<_UidList> createState() => _UidListState();
}

class _UidListState extends State<_UidList> {
  late final Stream<DatabaseEvent> _stream =
      FirebaseDatabase.instance.ref(widget.path).onValue;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _stream,
      builder: (context, snap) {
        // القائمة مخفية بقرار صاحب الحساب: قواعد القاعدة ترفض القراءة
        if (snap.hasError) return const Center(child: Text(_hiddenText));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final uids = _uidsOf(snap.data!);
        if (uids.isEmpty) {
          return Center(child: Text(widget.emptyText));
        }
        return ListView.builder(
          itemCount: uids.length,
          itemBuilder: (context, i) => _userTile(context, uids[i]),
        );
      },
    );
  }
}

/// الأصدقاء = من يتابعهم المستخدم ويتابعونه أيضاً
class _FriendsList extends StatefulWidget {
  final String uid;

  const _FriendsList({required this.uid});

  @override
  State<_FriendsList> createState() => _FriendsListState();
}

class _FriendsListState extends State<_FriendsList> {
  late final Stream<DatabaseEvent> _followers =
      FirebaseDatabase.instance.ref('followers/${widget.uid}').onValue;
  late final Stream<DatabaseEvent> _following =
      FirebaseDatabase.instance.ref('following/${widget.uid}').onValue;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _followers,
      builder: (context, a) => StreamBuilder<DatabaseEvent>(
        stream: _following,
        builder: (context, b) {
          if (a.hasError || b.hasError) {
            return const Center(child: Text(_hiddenText));
          }
          if (!a.hasData || !b.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final followers = _uidsOf(a.data!).toSet();
          final friends =
              _uidsOf(b.data!).where(followers.contains).toList();
          if (friends.isEmpty) {
            return const Center(child: Text('لا يوجد أصدقاء بعد'));
          }
          return ListView.builder(
            itemCount: friends.length,
            itemBuilder: (context, i) => _userTile(context, friends[i]),
          );
        },
      ),
    );
  }
}
