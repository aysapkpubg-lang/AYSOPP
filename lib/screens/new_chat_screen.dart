import 'package:firebase_auth/firebase_auth.dart' hide UserInfo;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'groups.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// شاشة البحث: قسم للمستخدمين (بالاسم أو اليوزر) وقسم للجروبات
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final String _myUid = FirebaseAuth.instance.currentUser!.uid;
  final _searchController = TextEditingController();
  String _query = '';

  late final Stream<DatabaseEvent> _usersStream =
      FirebaseDatabase.instance.ref('users').onValue;
  // آخر بحث برقم جروب (حتى لا يتكرر الطلب مع كل إعادة رسم)
  String _searchedCode = '';
  Future<String?>? _codeSearch;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // يتجاهل @ في بداية البحث
  String get _term => _query.startsWith('@') ? _query.substring(1) : _query;

  Widget _empty(String whenNoQuery) {
    return Center(
      child: Text(_query.isEmpty ? whenNoQuery : 'لا توجد نتائج لـ "$_query"'),
    );
  }

  Widget _users(AsyncSnapshot<DatabaseEvent> snap) {
    if (snap.hasError) return Center(child: Text('خطأ: ${snap.error}'));
    if (!snap.hasData) return const Center(child: CircularProgressIndicator());

    final raw = snap.data!.snapshot.value;
    final users = raw is Map
        ? raw.entries
            .where((e) => e.key != _myUid)
            .map((e) => UserInfo.fromValue(e.key as String, e.value))
            .where((u) =>
                _term.isEmpty ||
                u.name.toLowerCase().contains(_term) ||
                u.username.toLowerCase().contains(_term))
            .toList()
        : <UserInfo>[];
    users.sort((a, b) => a.name.compareTo(b.name));

    if (users.isEmpty) return _empty('لا يوجد مستخدمون آخرون بعد');

    return ListView.builder(
      itemCount: users.length,
      itemBuilder: (context, i) {
        final u = users[i];
        return UserLive(
          uid: u.uid,
          builder: (context, live) => ListTile(
            leading: UserAvatar(user: live),
            title: NameWithBadge(
              name: u.shownName,
              verified: u.verified, tier: u.tier, badgeHidden: u.badgeHidden,
              style: const TextStyle(fontSize: 16),
            ),
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: UsernameText(username: u.username),
            ),
            onTap: () => openUserProfile(context, u.uid),
          ),
        );
      },
    );
  }

  Widget _groups() {
    // الجروبات تظهر فقط برقمها الكامل، وليس بالاسم
    final code = normalizeDigits(_query);
    if (!RegExp(r'^[0-9]{12}$').hasMatch(code)) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'اكتب رقم الجروب كاملاً (12 رقماً)',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (code != _searchedCode) {
      _searchedCode = code;
      _codeSearch = findGroupByCode(code);
    }
    return FutureBuilder<String?>(
      future: _codeSearch,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('تعذر البحث: ${snap.error}'));
        }
        final gid = snap.data;
        if (gid == null) return _empty('لا توجد جروبات');
        return ListView(
          children: [GroupLiveTile(key: ValueKey(gid), gid: gid)],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // عكس الاتجاه (يمين ↔ يسار)
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('بحث'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(112),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) =>
                          setState(() => _query = v.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'اسم، @يوزر، أو رقم جروب...',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                      ),
                    ),
                  ),
                  const TabBar(
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white70,
                    indicatorColor: Colors.white,
                    tabs: [
                      Tab(text: 'المستخدمون'),
                      Tab(text: 'الجروبات'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          body: StreamBuilder<DatabaseEvent>(
            stream: _usersStream,
            builder: (context, usersSnap) {
              return TabBarView(
                children: [_users(usersSnap), _groups()],
              );
            },
          ),
        ),
      ),
    );
  }
}
