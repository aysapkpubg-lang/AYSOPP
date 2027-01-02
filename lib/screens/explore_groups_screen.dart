import '../chat_api/groups_api.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

import 'group_categories.dart';
import 'group_chat_screen.dart';
import 'group_invites.dart';
import 'groups.dart';

/// جروب عام كما هو في الفهرس public_groups/<gid>
class PublicGroup {
  final String id;
  final String name;
  final String description;
  final String category;

  const PublicGroup({
    required this.id,
    required this.name,
    required this.description,
    this.category = kDefaultCategory,
  });

  String get shownName => name.isEmpty ? 'جروب' : name;

  factory PublicGroup.fromValue(String id, Object? value) {
    final m = value is Map ? value : const {};
    return PublicGroup(
      id: id,
      name: '${m['name'] ?? ''}'.trim(),
      description: '${m['description'] ?? ''}'.trim(),
      category: '${m['category'] ?? kDefaultCategory}',
    );
  }
}

Map<String, dynamic> _asMap(Object? v) => v is Map
    ? v.map((k, val) => MapEntry(k.toString(), val))
    : <String, dynamic>{};

/// شاشة استكشاف الجروبات العامة: بطاقات منظمة، وعند الضغط تُعرض معاينة
class ExploreGroupsScreen extends StatefulWidget {
  const ExploreGroupsScreen({super.key});

  @override
  State<ExploreGroupsScreen> createState() => _ExploreGroupsScreenState();
}

class _ExploreGroupsScreenState extends State<ExploreGroupsScreen> {
  final _db = FirebaseDatabase.instance;
  final String _myUid = FirebaseAuth.instance.currentUser!.uid;

  StreamSubscription<dynamic>? _publicSub;
  StreamSubscription<dynamic>? _joinedSub;
  List<PublicGroup> _groups = [];
  Set<String> _joined = {};
  bool _loaded = false;
  bool _failed = false;
  String _query = '';
  // التصنيف المختار للتصفية، وnull يعني الكل
  String? _category;

  @override
  void initState() {
    super.initState();
    _loadPublicFromServer();
    _publicSub = Stream.periodic(const Duration(seconds: 30))
        .listen((_) => _loadPublicFromServer());
    _loadJoinedFromServer();
    _joinedSub = Stream.periodic(const Duration(seconds: 10))
        .listen((_) => _loadJoinedFromServer());
  }

  Future<void> _loadJoinedFromServer() async {
    final ids = await fetchMyServerGroupIds();
    if (!mounted || ids == null) return;
    setState(() => _joined = ids.toSet());
  }

  Future<void> _loadPublicFromServer() async {
    final list = await fetchPublicGroupsOnServer();
    if (!mounted) return;
    if (list == null) {
      if (!_loaded) setState(() => _failed = true);
      return;
    }
    final groups = list
        .map((m) => PublicGroup.fromValue('${m['id']}', m))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    setState(() {
      _groups = groups;
      _loaded = true;
      _failed = false;
    });
  }

  @override
  void dispose() {
    _publicSub?.cancel();
    _joinedSub?.cancel();
    super.dispose();
  }

  List<PublicGroup> get _visible {
    final q = _query.trim().toLowerCase();
    return _groups.where((g) {
      if (_category != null && g.category != _category) return false;
      if (q.isEmpty) return true;
      return g.name.toLowerCase().contains(q) ||
          g.description.toLowerCase().contains(q);
    }).toList();
  }

  // شرائح التصنيفات أسفل البحث: «الكل» ثم كل تصنيف
  Widget _categoryBar() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              label: const Text('الكل'),
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
            ),
          ),
          for (final c in kGroupCategories)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                avatar: Icon(c.icon, size: 16),
                label: Text(c.label),
                selected: _category == c.id,
                onSelected: (_) => setState(() => _category = c.id),
              ),
            ),
        ],
      ),
    );
  }

  void _open(PublicGroup g) {
    if (_joined.contains(g.id)) {
      openGroup(context, g.id);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _GroupPreviewSheet(
        group: g,
        onJoined: () {
          if (!mounted) return;
          Navigator.of(context).maybePop();
          openGroup(context, g.id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible;
    return Scaffold(
      appBar: AppBar(title: const Text('استكشاف الجروبات')),
      body: Column(
        children: [
          // الدعوات الواردة للانضمام إلى جروبات
          const GroupInvitesSection(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              textDirection: TextDirection.rtl,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'ابحث عن جروب',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          _categoryBar(),
          const SizedBox(height: 8),
          Expanded(child: _buildBody(items)),
        ],
      ),
    );
  }

  Widget _buildBody(List<PublicGroup> items) {
    if (_failed) {
      return const _EmptyState(
        icon: Icons.cloud_off_rounded,
        text: 'تعذر تحميل الجروبات العامة، حاول لاحقاً',
      );
    }
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return _EmptyState(
        icon: Icons.travel_explore_rounded,
        text: _query.isEmpty
            ? 'لا توجد جروبات عامة حتى الآن'
            : 'لا توجد نتائج مطابقة',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final g = items[i];
        return _GroupCard(
          group: g,
          joined: _joined.contains(g.id),
          onTap: () => _open(g),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyState({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Colors.white38),
          const SizedBox(height: 12),
          Text(text, style: const TextStyle(color: Colors.white60)),
        ],
      ),
    );
  }
}

/// عدد أعضاء الجروب يتحدث مباشرة
class _MemberCount extends StatelessWidget {
  final String gid;

  const _MemberCount({required this.gid});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance.ref('group_members/$gid').onSaved,
      builder: (context, snap) {
        final n = snap.data == null
            ? null
            : _asMap(snap.data!.snapshot.value).length;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_alt_rounded, size: 15, color: Colors.white54),
            const SizedBox(width: 5),
            Text(
              n == null ? '...' : '$n عضو',
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        );
      },
    );
  }
}

class _GroupCard extends StatelessWidget {
  final PublicGroup group;
  final bool joined;
  final VoidCallback onTap;

  const _GroupCard({
    required this.group,
    required this.joined,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF1B3A66), Color(0xFF132544)],
            ),
            border: Border.all(color: const Color(0x1FFFFFFF)),
          ),
          child: Row(
            children: [
              ClipOval(
                child: GroupAvatar(gid: group.id, radius: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.shownName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                    if (group.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        group.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: Colors.white70),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      categoryLabel(group.category),
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF6CB8FF)),
                    ),
                    const SizedBox(height: 4),
                    _MemberCount(gid: group.id),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(joined: joined),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool joined;

  const _StatusChip({required this.joined});

  @override
  Widget build(BuildContext context) {
    final color = joined ? const Color(0xFF4FC3F7) : Colors.white70;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        joined ? 'عضو' : 'معاينة',
        style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// معاينة الجروب قبل الانضمام: الصورة والوصف وعدد الأعضاء وزر الانضمام
class _GroupPreviewSheet extends StatefulWidget {
  final PublicGroup group;
  final VoidCallback onJoined;

  const _GroupPreviewSheet({required this.group, required this.onJoined});

  @override
  State<_GroupPreviewSheet> createState() => _GroupPreviewSheetState();
}

class _GroupPreviewSheetState extends State<_GroupPreviewSheet> {
  bool _joining = false;

  Future<void> _join() async {
    setState(() => _joining = true);
    try {
      await joinGroup(widget.group.id);
      if (mounted) widget.onJoined();
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.code == 'permission-denied'
            ? 'لا يمكنك الانضمام إلى هذا الجروب'
            : 'تعذر الانضمام: ${e.message ?? e.code}'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(child: GroupAvatar(gid: g.id, radius: 44)),
          const SizedBox(height: 14),
          Text(
            g.shownName,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Center(child: _MemberCount(gid: g.id)),
          if (g.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white.withValues(alpha: 0.05),
                border: Border.all(color: const Color(0x1FFFFFFF)),
              ),
              child: Text(
                g.description,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _joining ? null : _join,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: _joining
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('انضمام إلى الجروب'),
          ),
        ],
      ),
    );
  }
}
