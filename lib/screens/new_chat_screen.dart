import 'package:firebase_auth/firebase_auth.dart' hide UserInfo;
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'groups.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// شاشة البحث: قائمة واحدة تجمع المستخدمين (بالاسم أو اليوزر) والجروب (بالرقم التسلسلي)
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
      FirebaseDatabase.instance.ref('users').onSaved;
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

  // المستخدمون المطابقون للبحث (بدون تبويب منفصل)
  List<Widget> _userTiles(AsyncSnapshot<DatabaseEvent> snap) {
    if (snap.hasError) return [Center(child: Text('خطأ: ${snap.error}'))];
    if (!snap.hasData) {
      return const [
        Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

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

    return [
      for (final u in users)
        UserLive(
          uid: u.uid,
          builder: (context, live) => ListTile(
            leading: UserAvatar(user: live),
            title: NameWithBadge(
              name: u.shownName,
              verified: u.verified, goldVerified: u.goldVerified, tier: u.tier, badgeHidden: u.badgeHidden,
              style: const TextStyle(fontSize: 16),
            ),
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: UsernameText(username: u.username),
            ),
            onTap: () => openUserProfile(context, u.uid),
          ),
        ),
    ];
  }

  // الجروب يظهر عند كتابة رقمه التسلسلي الكامل (12 رقماً)
  Widget _groupSection(String code) {
    if (code != _searchedCode) {
      _searchedCode = code;
      _codeSearch = findGroupByCode(code);
    }
    return FutureBuilder<String?>(
      future: _codeSearch,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('تعذر البحث: ${snap.error}'),
          );
        }
        final gid = snap.data;
        if (gid == null) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('لا يوجد جروب بهذا الرقم'),
          );
        }
        return GroupLiveTile(key: ValueKey(gid), gid: gid);
      },
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, color: Colors.white60),
        ),
      );

  // قائمة واحدة: الجروب (إن طابق الرقم) ثم المستخدمون
  Widget _results(AsyncSnapshot<DatabaseEvent> usersSnap) {
    final code = normalizeDigits(_query);
    final isCode = RegExp(r'^[0-9]{12}$').hasMatch(code);
    final users = _userTiles(usersSnap);

    final children = <Widget>[
      if (isCode) ...[_header('الجروب'), _groupSection(code)],
      if (users.isNotEmpty) ...[
        if (isCode) _header('المستخدمون'),
        ...users,
      ],
    ];

    if (children.isEmpty) {
      return _empty('ابحث باسم المستخدم أو الرقم التسلسلي للجروب');
    }
    return ListView(children: children);
  }

  @override
  Widget build(BuildContext context) {
    // عكس الاتجاه (يمين ↔ يسار)
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بحث'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'اسم، @يوزر، أو الرقم التسلسلي للجروب...',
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
          ),
        ),
        body: StreamBuilder<DatabaseEvent>(
          stream: _usersStream,
          builder: (context, usersSnap) => _results(usersSnap),
        ),
      ),
    );
  }
}
