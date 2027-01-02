import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../chat_api/groups_api.dart' show banMemberOnServer, unbanMemberOnServer, fetchGroupInfoOnServer, fetchGroupSettingsOnServer, fetchJoinRequestsOnServer, fetchMembersOnServer, fetchMyJoinPendingOnServer, fetchMyRoleOnServer;
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'avatar_service.dart';
import 'group_actions_screen.dart';
import 'group_presence.dart';
import 'group_filter_screen.dart';
import 'group_invites.dart';
import 'group_stats_screen.dart';
import 'group_welcome.dart';
import 'groups.dart';
import 'join_requests_screen.dart';
import 'profile_widgets.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

class GroupInfoScreen extends StatefulWidget {
  final String groupId;

  const GroupInfoScreen({super.key, required this.groupId});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final String _myUid = currentUserId()!;
  final _db = FirebaseDatabase.instance;

  late final Stream<DatabaseEvent> _groupStream =
      _db.ref('groups/${widget.groupId}').onSaved;
  late final Stream<DatabaseEvent> _membersStream =
      _db.ref('group_members/${widget.groupId}').onSaved;
  Stream<DatabaseEvent>? _bannedListStream;

  String _ownerUid = '';
  bool _isPrivate = false;
  bool _codeRequested = false;
  // إعدادات الجروب من الخادم: الخصوصية والوضع البطيء، وتُحدَّث دورياً
  bool? _serverIsPrivate;
  int? _serverSlow;
  Timer? _settingsTimer;
  // دور المستخدم في الجروب من الخادم: null = ليس عضواً، و'banned' للمحظور
  String? _myMembership;
  bool _membershipLoaded = false;
  // طلب الانضمام المعلق لي في الجروب الخاص، من الخادم
  bool _joinPending = false;
  // معلومات الجروب الأساسية من الخادم، وعدد طلبات الانضمام (للمالك والمشرفين)
  Map<String, dynamic>? _infoSrv;
  int _joinReqCount = 0;
  // قائمة الأعضاء من الخادم، تشمل المحظورين بدور banned
  List<Map<String, dynamic>> _membersSrv = [];
  bool _membersLoaded = false;
  bool _effPrivate(GroupInfo g) => _serverIsPrivate ?? g.isPrivate;

  Future<void> _loadSettings() async {
    final st = await fetchGroupSettingsOnServer(widget.groupId);
    final role = await fetchMyRoleOnServer(widget.groupId);
    final pending = await fetchMyJoinPendingOnServer(widget.groupId);
    final mem = await fetchMembersOnServer(widget.groupId);
    final info = await fetchGroupInfoOnServer(widget.groupId);
    final jr = await fetchJoinRequestsOnServer(widget.groupId);
    if (!mounted) return;
    if (info != null) _infoSrv = info;
    _joinReqCount = jr?.length ?? 0;
    if (mem != null) {
      _membersSrv = mem.map((m) => <String, dynamic>{
        'uid': m['user_uid'],
        'role': m['role'],
        'joinedAt': DateTime.tryParse('${m['joined_at']}')?.millisecondsSinceEpoch ?? 0,
      }).toList();
      _membersLoaded = true;
    }
    if (pending != null) _joinPending = pending;
    if (role != 'unknown') {
      _myMembership = role;
      _membershipLoaded = true;
    }
    if (st == null) {
      setState(() {});
      return;
    }
    setState(() {
      _serverIsPrivate = st['isPrivate'] == true;
      _serverSlow = st['slowModeSeconds'] is num ? (st['slowModeSeconds'] as num).toInt() : 0;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _settingsTimer = Timer.periodic(const Duration(seconds: 20), (_) => _loadSettings());
  }

  @override
  void dispose() {
    _settingsTimer?.cancel();
    super.dispose();
  }
  // دوري في الجروب: 'admin' للمالك والمشرفين، و'member' للبقية
  String _myRole = 'member';
  bool get _isRealOwner => _ownerUid == _myUid;
  // صلاحيات الإدارة لصاحب الجروب فقط (حذف الجروب وتعديله وترقية المشرفين)
  bool get _isOwner => _isRealOwner;
  // المشرف والمالك يستطيعان الطرد والمنع وفك المنع
  bool get _canModerate => _isOwner || _myRole == 'admin';

  Future<void> _toggleRole(String uid, String name, bool isMod) async {
    final ok = await _confirm(
      isMod ? 'إزالة الإشراف' : 'ترقية لمشرف',
      isMod
          ? 'سيُزال الإشراف عن $name.'
          : '$name سيصبح مشرفاً: يستطيع طرد الأعضاء ومنعهم وحذف الرسائل.',
      isMod ? 'إزالة' : 'ترقية',
    );
    if (!ok) return;
    await _run(() async {
      final newRole = isMod ? 'member' : 'admin';
      await setMemberRole(widget.groupId, uid, newRole);
      await logGroupAction(widget.groupId,
          action: isMod ? 'remove_admin' : 'set_admin', target: uid);
    });
  }

  bool _uploading = false;

  Future<void> _changePhoto() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final saved = await pickAndSaveGroupAvatar(widget.groupId);
      if (saved != null) _showMessage('تم تحديث صورة الجروب');
    } on FirebaseException catch (e) {
      _showMessage('تعذر حفظ الصورة: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage('تعذر حفظ الصورة: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _delete() async {
    if (!await _confirm('حذف الجروب',
        'سيُحذف الجروب ورسائله وأعضاؤه نهائياً. هل أنت متأكد؟', 'حذف')) {
      return;
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    await _run(() async {
      await deleteGroup(widget.groupId);
      if (mounted) navigator.pop(true);
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseException catch (e) {
      _showMessage('تعذر تنفيذ الإجراء: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage('تعذر تنفيذ الإجراء: $e');
    }
  }

  Future<void> _kick(String uid, String name) async {
    if (!await _confirm('طرد العضو', 'هل تريد طرد $name من الجروب؟', 'طرد')) {
      return;
    }
    await _run(() async {
      await removeMember(widget.groupId, uid);
      await logGroupAction(widget.groupId, action: 'kick', target: uid);
    });
  }

  Future<void> _ban(String uid, String name) async {
    if (!await _confirm(
        'منع العضو', 'سيُطرد $name من الجروب ولن يستطيع الانضمام مرة أخرى.', 'منع')) {
      return;
    }
    await _run(() async {
      // الخادم يمنع الكتابة والانضمام، فيُنفَّذ أولاً
      if (!await banMemberOnServer(widget.groupId, uid)) throw Exception('تعذّر حظر العضو على الخادم');
      await _db.ref().update({
        'group_banned/${widget.groupId}/$uid': true,
        'group_members/${widget.groupId}/$uid': null,
        'user_groups/$uid/${widget.groupId}': null,
      });
      await logGroupAction(widget.groupId, action: 'ban', target: uid);
    });
  }

  Future<void> _unban(String uid) async {
    await _run(() async {
      if (!await unbanMemberOnServer(widget.groupId, uid)) throw Exception('تعذّر رفع الحظر على الخادم');
      await _db.ref('group_banned/${widget.groupId}/$uid').remove();
      await logGroupAction(widget.groupId, action: 'unban', target: uid);
    });
  }

  Future<void> _mute(String uid, String name) async {
    final choice = await showDialog<Duration>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SimpleDialog(
          title: Text('كتم $name'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, const Duration(hours: 1)),
              child: const Text('ساعة'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, const Duration(days: 1)),
              child: const Text('يوم'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, const Duration(days: 7)),
              child: const Text('أسبوع'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, Duration.zero),
              child: const Text('فك الكتم'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    if (choice == Duration.zero) {
      await _run(() async {
        await unmuteMember(widget.groupId, uid);
        await logGroupAction(widget.groupId, action: 'unmute', target: uid);
      });
    } else {
      await _run(() async {
        await muteMember(widget.groupId, uid, choice);
        await logGroupAction(widget.groupId,
            action: 'mute',
            target: uid,
            detail: 'مدة الكتم: ${choice.inHours} ساعة');
      });
    }
  }

  Future<void> _leave() async {
    if (!await _confirm('مغادرة الجروب', 'هل تريد مغادرة هذا الجروب؟', 'مغادرة')) {
      return;
    }
    await _run(() => leaveGroup(widget.groupId));
  }

  Future<void> _join() async {
    if (_isPrivate) {
      await _run(() => requestJoin(widget.groupId));
      if (mounted) setState(() => _joinPending = true);
      return;
    }
    await _run(() => joinGroup(widget.groupId));
  }

  // زر الطلب للجروب الخاص، ويتحول إلى إلغاء الطلب إذا كان معلقاً
  Widget _requestButton() {
    if (_joinPending) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: () async {
          await _run(() => cancelJoinRequest(widget.groupId));
          if (mounted) setState(() => _joinPending = false);
        },
        icon: const Icon(Icons.hourglass_top_rounded),
        label: const Text('طلبك قيد المراجعة، اضغط للإلغاء'),
      );
    }
    return FilledButton.icon(
      style: _bigButton,
      onPressed: _join,
      icon: const Icon(Icons.lock_person_rounded),
      label: const Text('طلب انضمام'),
    );
  }

  // يستبدل الحقول المخزنة في الخادم (الاسم والوصف والمالك والكود والخصوصية) بقيمه، ويبقي الباقي من Firebase
  GroupInfo _withServer(GroupInfo g) {
    final sv = _infoSrv;
    if (sv == null) return g;
    return GroupInfo(
      id: g.id,
      name: '${sv['name'] ?? g.name}',
      description: '${sv['description'] ?? g.description}',
      pinned: g.pinned,
      verified: g.verified,
      ownerUid: '${sv['ownerUid'] ?? g.ownerUid}',
      code: '${sv['code'] ?? g.code}',
      isPrivate: _serverIsPrivate ?? g.isPrivate,
      welcome: g.welcome,
      rules: g.rules,
      category: g.category,
    );
  }

  // بطاقة المالك: تحويل الجروب بين خاص وعام
  Widget _privacyCard(GroupInfo g) {
    return _card(
      SwitchListTile(
        secondary: Icon(_effPrivate(g) ? Icons.lock_rounded : Icons.public_rounded),
        title: const Text('جروب خاص'),
        subtitle: Text(_effPrivate(g)
            ? 'الانضمام بطلب يقبله المشرف'
            : 'الانضمام مباشر لأي مستخدم'),
        value: _effPrivate(g),
        onChanged: (v) {
          setState(() => _serverIsPrivate = v);
          _run(() => setGroupPrivate(widget.groupId, v));
        },
      ),
    );
  }

  // بطاقة الوضع البطيء للمالك والمشرفين: اختيار الفاصل بين رسائل الأعضاء
  Widget _slowModeCard() {
    return Builder(
      builder: (context) {
        final current = _serverSlow ?? 0;
        final scheme = Theme.of(context).colorScheme;
        return _card(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.hourglass_bottom_rounded,
                          size: 20, color: scheme.primary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'الوضع البطيء',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: current > 0
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        current > 0 ? 'مفعّل' : 'معطّل',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: current > 0
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    current > 0
                        ? 'يستطيع العضو إرسال رسالة واحدة كل ${slowModeLabel(current)}، ويظهر له مؤقت انتظار. المالك والمشرفون مستثنون.'
                        : 'اختر فاصلاً زمنياً بين رسائل كل عضو للحد من الإزعاج.',
                    key: ValueKey(current),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in slowModeOptions)
                      ChoiceChip(
                        label: Text(slowModeLabel(s)),
                        selected: current == s,
                        showCheckmark: false,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        onSelected: (_) {
                          if (current != s) {
                            _run(() => setSlowMode(widget.groupId, s));
                          }
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // مدخل طلبات الانضمام للمالك والمشرفين مع عدد الطلبات المعلقة
  Widget _requestsEntry() {
    if (!_isPrivate) return const SizedBox.shrink();
    return Builder(
      builder: (context) {
        final n = _joinReqCount;
        final scheme = Theme.of(context).colorScheme;
        return _card(
          ListTile(
            leading: const Icon(Icons.how_to_reg_rounded),
            title: const Text('طلبات الانضمام'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (n > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$n',
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_left_rounded),
              ],
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => JoinRequestsScreen(groupId: widget.groupId),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------- الأقسام ----------

  // بطاقة بإطار موحّد مع صفحات الملف الشخصي
  Widget _card(Widget child) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(24),
        child: child,
      ),
    );
  }

  ButtonStyle get _bigButton => FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      );

  Widget _header(GroupInfo g) {
    final theme = Theme.of(context);
    final bannerH = MediaQuery.of(context).padding.top + kToolbarHeight + 100;
    const r = 56.0; // نصف قطر الصورة مع الحلقة
    // لون ثابت لكل جروب
    final hue = (g.id.hashCode % 360).abs().toDouble();
    final c1 = HSLColor.fromAHSL(1, hue, 0.70, 0.50).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 60) % 360, 0.55, 0.18).toColor();

    return Column(
      children: [
        SizedBox(
          height: bannerH + r,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: bannerH,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(40)),
                    gradient: LinearGradient(
                      colors: [c1, c2],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: bannerH - r,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.scaffoldBackgroundColor,
                      boxShadow: [
                        BoxShadow(
                          color: c1.withValues(alpha: 0.4),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    // المالك يضغط على الصورة لتغييرها
                    child: GestureDetector(
                      onTap: _isOwner ? _changePhoto : null,
                      child: Stack(
                        children: [
                          GroupAvatar(gid: g.id, radius: r - 5),
                          if (_isOwner)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: theme.colorScheme.primary,
                                child: _uploading
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: theme.colorScheme.onPrimary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.photo_camera_rounded,
                                        size: 17,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: NameWithBadge(
            name: g.shownName,
            verified: g.verified,
            badgeSize: 22,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (g.code.isNotEmpty)
                // رقم الجروب: اضغط للنسخ
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: g.code));
                    _showMessage('تم نسخ رقم الجروب');
                  },
                  child: ProfileChip(
                    icon: Icons.copy_rounded,
                    text: g.code,
                    color: theme.colorScheme.primary,
                  ),
                ),
              if (g.pinned)
                const ProfileChip(
                  icon: Icons.push_pin_rounded,
                  text: 'مثبّت',
                  color: Colors.orange,
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (g.description.isNotEmpty)
          _card(
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  g.description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.5),
                ),
              ),
            ),
          ),
        if (_isOwner)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: FilledButton.icon(
              style: _bigButton,
              onPressed: () => showGroupEditor(context, existing: g),
              icon: const Icon(Icons.edit_rounded),
              label: const Text('تعديل الجروب'),
            ),
          ),
      ],
    );
  }

  // زر الانضمام / المغادرة حسب حالتي
  Widget _membershipAction() {
    if (_isRealOwner) return const SizedBox.shrink();
    if (!_membershipLoaded) return const SizedBox.shrink();
    final banned = _myMembership == 'banned';
    final member = _myMembership != null && !banned;

    Widget child;
    if (banned) {
      child = const Text('تم منعك من الانضمام إلى هذا الجروب');
    } else if (member) {
      child = OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: Colors.red,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: _leave,
        icon: const Icon(Icons.logout_rounded),
        label: const Text('مغادرة الجروب'),
      );
    } else {
      child = _isPrivate
          ? _requestButton()
          : FilledButton.icon(
              style: _bigButton,
              onPressed: _join,
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('انضمام للجروب'),
            );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Center(child: child),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget _members() {
    return Builder(
      builder: (context) {
        if (!_membersLoaded) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        // المحظورون يظهرون في قائمة المحظورين فقط
        final members = _membersSrv.where((m) => m['role'] != 'banned').toList();
        members.sort((a, b) {
          final ar = a['role'] == 'admin' ? 0 : 1;
          final br = b['role'] == 'admin' ? 0 : 1;
          if (ar != br) return ar.compareTo(br);
          return (a['joinedAt'] as int).compareTo(b['joinedAt'] as int);
        });
        _myRole = 'member';
        for (final m in members) {
          if (m['uid'] == _myUid) _myRole = m['role'] as String;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('الأعضاء (${members.length})'),
                  if (members.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('لا يوجد أعضاء بعد'),
                    ),
                  for (final m in members)
                    _memberTile(m['uid'] as String, m['role'] as String),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            // هنا بعد معرفة دوري، حتى يرى المشرف قائمة الممنوعين
            _banned(),
          ],
        );
      },
    );
  }

  Widget _memberTile(String uid, String role) {
    final isOwnerUid = uid == _ownerUid;
    final isMod = role == 'admin' && !isOwnerUid;
    final canTarget = uid != _myUid && !isOwnerUid;
    // المالك يطرد ويمنع الجميع ويرقّي، والمشرف يطرد ويمنع الأعضاء العاديين فقط
    final canKickOrBan = canTarget && (_isOwner || (_canModerate && !isMod));
    final canChangeRole = canTarget && _isOwner;
    return UserLive(
      uid: uid,
      builder: (context, u) {
        return ListTile(
          leading: UserAvatar(user: u, openProfileOnTap: false),
          title: Row(
            children: [
              Flexible(
                child: NameWithBadge(
                  name: u.shownName,
                  verified: u.verified, goldVerified: u.goldVerified,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
              if (isOwnerUid || isMod) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(isOwnerUid ? 'المالك' : 'مشرف',
                      style: const TextStyle(fontSize: 10)),
                ),
              ],
            ],
          ),
          subtitle: UsernameText(username: u.username),
          onTap: () => openUserProfile(context, uid),
          trailing: (canKickOrBan || canChangeRole)
              ? PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'role') _toggleRole(uid, u.shownName, isMod);
                    if (v == 'kick') _kick(uid, u.shownName);
                    if (v == 'mute') _mute(uid, u.shownName);
                    if (v == 'ban') _ban(uid, u.shownName);
                  },
                  itemBuilder: (_) => [
                    if (canChangeRole)
                      PopupMenuItem(
                        value: 'role',
                        child: Text(isMod ? 'إزالة الإشراف' : 'ترقية لمشرف'),
                      ),
                    if (canKickOrBan)
                      const PopupMenuItem(value: 'mute', child: Text('كتم')),
                    if (canKickOrBan)
                      const PopupMenuItem(value: 'kick', child: Text('طرد')),
                    if (canKickOrBan)
                      const PopupMenuItem(
                          value: 'ban', child: Text('طرد ومنع من الانضمام')),
                  ],
                )
              : null,
        );
      },
    );
  }

  Widget _banned() {
    if (!_canModerate) return const SizedBox.shrink();
    final uids = _membersSrv
        .where((m) => m['role'] == 'banned')
        .map((m) => m['uid'] as String)
        .toList();
    if (uids.isEmpty) return const SizedBox.shrink();

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('الممنوعون من الانضمام (${uids.length})'),
          for (final uid in uids)
            UserLive(
              uid: uid,
              builder: (context, u) => ListTile(
                leading: UserAvatar(user: u, openProfileOnTap: false),
                title: NameWithBadge(
                  name: u.shownName,
                  verified: u.verified, goldVerified: u.goldVerified,
                  style: const TextStyle(fontSize: 16),
                ),
                subtitle: UsernameText(username: u.username),
                onTap: () => openUserProfile(context, uid),
                trailing: TextButton(
                  onPressed: () => _unban(uid),
                  child: const Text('السماح بالانضمام'),
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: Colors.white,
          title: const Text(
            'معلومات الجروب',
            style: TextStyle(
              color: Colors.white,
              shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
            ),
          ),
        ),
        body: StreamBuilder<DatabaseEvent>(
          stream: _groupStream,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snap.data!.snapshot.exists) {
              return const Center(child: Text('هذا الجروب غير موجود'));
            }
            final g = _withServer(GroupInfo.fromValue(
                widget.groupId, snap.data!.snapshot.value));
            _ownerUid = g.ownerUid;
            _isPrivate = _effPrivate(g);
            if (g.code.isEmpty && _isOwner && !_codeRequested) {
              _codeRequested = true;
              ensureGroupCode(g.id);
            }

            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(g),
                  _card(
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.people_alt_rounded, size: 18),
                          const SizedBox(width: 8),
                          GroupOnlineText(
                            gid: widget.groupId,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (hasWelcomeContent(g))
                    _card(
                      ListTile(
                        leading: const Icon(Icons.rule_rounded),
                        title: const Text('قواعد الجروب والترحيب'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => showGroupWelcome(context, g),
                      ),
                    ),
                  _membershipAction(),
                  if (_isOwner) _privacyCard(g),
                  if (_isOwner)
                    _card(
                      ListTile(
                        leading: const Icon(Icons.block_rounded),
                        title: const Text('فلتر الكلمات المحظورة'),
                        subtitle: const Text(
                            'تحديد الكلمات الممنوعة وإجراء المنع أو الاستبدال'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                GroupFilterScreen(groupId: widget.groupId),
                          ),
                        ),
                      ),
                    ),
                  if (_isOwner)
                    _card(
                      ListTile(
                        leading: const Icon(Icons.insights_rounded),
                        title: const Text('إحصائيات الجروب'),
                        subtitle: const Text(
                            'عدد الرسائل والأعضاء النشطون يومياً'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                GroupStatsScreen(groupId: widget.groupId),
                          ),
                        ),
                      ),
                    ),
                  if (_isOwner)
                    _card(
                      ListTile(
                        leading: const Icon(Icons.history_rounded),
                        title: const Text('سجل الإجراءات'),
                        subtitle: const Text(
                            'الحظر والكتم والحذف والإشراف، مع المشرف المسؤول عن كل إجراء'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                GroupActionsScreen(groupId: widget.groupId),
                          ),
                        ),
                      ),
                    ),
                  if (_canModerate)
                    _card(
                      ListTile(
                        leading: const Icon(Icons.person_add_alt_1_rounded),
                        title: const Text('إضافة عضو'),
                        subtitle: const Text(
                            'إرسال دعوة لمستخدم بالاسم، وتخضع لإعداداته في الخصوصية'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => showInviteDialog(context, widget.groupId),
                      ),
                    ),
                  if (_canModerate) _requestsEntry(),
                  if (_canModerate) _slowModeCard(),
                  _members(),
                  if (_isOwner)
                    TextButton.icon(
                      onPressed: _delete,
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      icon: const Icon(Icons.delete_forever_rounded),
                      label: const Text('حذف الجروب'),
                    ),
                  SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
