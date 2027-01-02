import '../chat_api/groups_api.dart';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'avatar_service.dart';
import '../data/local_store.dart';
import 'group_categories.dart';
import 'drafts.dart';
import 'unread.dart';
import 'group_chat_screen.dart';
import 'social_actions.dart';
import 'verified_badge.dart';

/// بيانات الجروب كما هي في groups/gid
class GroupInfo {
  final String id;
  final String name;
  final String description;
  final bool pinned;
  final bool verified;
  final String ownerUid;
  /// رقم الجروب (12 رقماً) ولا يتغير
  final String code;
  /// الجروب الخاص: الانضمام إليه بطلب يقبله المشرف
  final bool isPrivate;
  /// رسالة الترحيب التي تظهر للعضو عند انضمامه (يكتبها المالك)
  final String welcome;
  /// قواعد الجروب (يكتبها المالك)
  final String rules;
  /// تصنيف الجروب (يُختار مرة واحدة عند الإنشاء)
  final String category;

  const GroupInfo({
    required this.code,
    required this.ownerUid,
    required this.id,
    required this.name,
    required this.description,
    required this.pinned,
    required this.verified,
    this.isPrivate = false,
    this.welcome = '',
    this.rules = '',
    this.category = 'other',
  });

  factory GroupInfo.fromValue(String id, Object? value) {
    final m = value is Map ? value : const {};
    return GroupInfo(
      id: id,
      name: '${m['name'] ?? ''}'.trim(),
      description: '${m['description'] ?? ''}'.trim(),
      pinned: m['pinned'] == true,
      verified: m['isVerified'] == true,
      ownerUid: '${m['ownerUid'] ?? ''}',
      code: '${m['code'] ?? ''}',
      isPrivate: m['isPrivate'] == true,
      welcome: '${m['welcome'] ?? ''}'.trim(),
      rules: '${m['rules'] ?? ''}'.trim(),
      category: '${m['category'] ?? 'other'}',
    );
  }

  String get shownName => name.isEmpty ? 'جروب' : name;
}

/// قائمة الجروبات من لقطة قاعدة البيانات (المثبّتة أولاً ثم بالاسم)
List<GroupInfo> parseGroups(Object? raw) {
  if (raw is! Map) return [];
  final list = raw.entries
      .map((e) => GroupInfo.fromValue(e.key as String, e.value))
      .toList();
  list.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return a.name.compareTo(b.name);
  });
  return list;
}

String get _myUid => FirebaseAuth.instance.currentUser!.uid;

/// رقم عشوائي من 12 رقماً (لا يبدأ بصفر)
String generateGroupCode() {
  final r = Random.secure();
  return '${1 + r.nextInt(9)}${List.generate(11, (_) => r.nextInt(10)).join()}';
}

/// يمنح رقماً للجروبات القديمة التي ليس لها رقم، ويسجله في فهرس الأرقام
Future<void> ensureGroupCode(String gid) async {
  final db = FirebaseDatabase.instance;
  try {
    // رقم قديم في Firebase يُسلَّم للخادم أولاً، والخادم يحتفظ بالأول فقط
    final old = (await db.ref('groups/$gid/code').get()).value;
    if (old is String && old.isNotEmpty) await setGroupCodeOnServer(gid, old);
    // الخادم يولّد الرقم إن لم يكن موجوداً ويعيده
    final code = await ensureGroupCodeOnServer(gid);
    if (code == null) return;
    final index = db.ref('group_codes/$code');
    if (!(await index.get()).exists) await index.set(gid);
  } catch (_) {}
}

/// يبحث عن جروب برقمه الكامل عبر الفهرس
Future<String?> findGroupByCode(String code) async {
  // الخادم أولاً، ثم الفهرس القديم في Firebase احتياطاً
  final fromServer = await fetchGroupIdByCode(code);
  if (fromServer != null) return fromServer;
  final v =
      (await FirebaseDatabase.instance.ref('group_codes/$code').get()).value;
  return v is String ? v : null;
}

/// يبني الفهارس للجروبات الموجودة (يشغله الأدمن، وآمن عند تكراره)
Future<void> migrateGroupIndexes() async {
  final db = FirebaseDatabase.instance;
  final groups = parseGroups((await db.ref('groups').get()).value);
  for (final g in groups) {
    try {
      if (g.code.isEmpty) await ensureGroupCode(g.id);
      final members = (await db.ref('group_members/${g.id}').get()).value;
      await db.ref().update({
        if (g.code.isNotEmpty) 'group_codes/${g.code}': g.id,
        'public_groups/${g.id}': g.isPrivate
            ? null
            : {'name': g.name, 'description': g.description, 'ownerUid': g.ownerUid},
        'pinned_groups/${g.id}': g.pinned ? true : null,
        if (members is Map)
          for (final uid in members.keys) 'user_groups/$uid/${g.id}': true,
      });
    } catch (_) {}
  }
}

/// يوحّد الرقم المكتوب في البحث (أرقام عربية ومسافات)
String normalizeDigits(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  // نحذف المسافات والشرطات وعلامات الاتجاه غير المرئية
  var out = text.replaceAll(RegExp(r'[\s\-\u200c\u200d\u200e\u200f]'), '');
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  return out;
}

/// يصلح فهرس الأرقام للجروبات التي يملكها المستخدم الحالي.
/// القواعد تسمح للمالك فقط بكتابة رقم جروبه، فالأعضاء الآخرون يتجاهلهم.
Future<void> healOwnedGroupCodes() async {
  final db = FirebaseDatabase.instance;
  try {
    final mine = (await db.ref('user_groups/$_myUid').get()).value;
    if (mine is! Map) return;
    for (final gid in mine.keys.cast<String>()) {
      final owner = (await db.ref('groups/$gid/ownerUid').get()).value;
      if (owner == _myUid) await ensureGroupCode(gid);
    }
  } catch (_) {}
}

/// الانضمام للجروب العام مباشرة (القواعد تمنع المحظور من الانضمام)
Future<void> joinGroup(String gid) {
  joinGroupOnServer(gid);
  return FirebaseDatabase.instance.ref().update({
    'group_members/$gid/$_myUid': {
      'role': 'member',
      'joinedAt': ServerValue.timestamp,
    },
    'user_groups/$_myUid/$gid': true,
  });
}

/// خيارات الفاصل بين الرسائل بالثواني (0 = معطّل)
const List<int> slowModeOptions = [0, 10, 30, 60, 300];

/// نص عرض الفاصل: «30 ثانية» أو «دقيقة» أو «5 دقائق»
String slowModeLabel(int seconds) {
  if (seconds <= 0) return 'معطّل';
  if (seconds == 60) return 'دقيقة';
  if (seconds > 60) return '${seconds ~/ 60} دقائق';
  if (seconds >= 3 && seconds <= 10) return '$seconds ثوانٍ';
  return '$seconds ثانية';
}

/// نص المؤقت داخل الدائرة: «45» أو «4:32» عندما يزيد عن دقيقة
String slowModeCountdownText(int seconds) {
  if (seconds < 60) return '$seconds';
  final m = seconds ~/ 60;
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// تفعيل الوضع البطيء أو تعطيله (المشرفون والمالك فقط)
Future<void> setSlowMode(String gid, int seconds) async {
  if (!await patchGroupSettingsOnServer(gid, slowModeSeconds: seconds)) throw Exception('تعذّر حفظ الوضع البطيء على الخادم');
  await FirebaseDatabase.instance.ref('group_slow/$gid').set(seconds);
}

/// إرسال طلب انضمام لجروب خاص
Future<void> requestJoin(String gid) async {
  if (!await requestJoinOnServer(gid)) throw Exception('تعذّر إرسال الطلب على الخادم');
  await FirebaseDatabase.instance
      .ref('join_requests/$gid/$_myUid')
      .set({'requestedAt': ServerValue.timestamp});
}

/// إلغاء طلب الانضمام الذي أرسلته
Future<void> cancelJoinRequest(String gid) async {
  if (!await deleteJoinOnServer(gid, _myUid)) throw Exception('تعذّر إلغاء الطلب على الخادم');
  await FirebaseDatabase.instance.ref('join_requests/$gid/$_myUid').remove();
}

/// قبول طلب انضمام: يصبح صاحبه عضواً ويُحذف الطلب
Future<void> approveJoinRequest(String gid, String uid) async {
  // الخادم يحدد من يستطيع الكتابة في الجروب، فيُنفَّذ أولاً
  if (!await approveJoinOnServer(gid, uid)) throw Exception('تعذّر قبول العضو على الخادم');
  await FirebaseDatabase.instance.ref().update({
    'group_members/$gid/$uid': {
      'role': 'member',
      'joinedAt': ServerValue.timestamp,
    },
    'user_groups/$uid/$gid': true,
    'join_requests/$gid/$uid': null,
  });
}

/// رفض طلب انضمام
Future<void> rejectJoinRequest(String gid, String uid) async {
  if (!await deleteJoinOnServer(gid, uid)) throw Exception('تعذّر رفض الطلب على الخادم');
  await FirebaseDatabase.instance.ref('join_requests/$gid/$uid').remove();
}

/// تغيير خصوصية الجروب. عند التحويل إلى عام تُحذف الطلبات المعلقة واحداً واحداً
/// (القواعد تسمح بحذف كل طلب على حدة، لا بحذف المسار كله)
Future<void> setGroupPrivate(String gid, bool isPrivate) async {
  if (!await patchGroupSettingsOnServer(gid, isPrivate: isPrivate)) throw Exception('تعذّر تغيير الخصوصية على الخادم');
  final db = FirebaseDatabase.instance;
  final updates = <String, Object?>{'groups/$gid/isPrivate': isPrivate};
  // الفهرس العام: يُضاف الجروب عند التحويل إلى عام ويُحذف عند التحويل إلى خاص
  if (isPrivate) {
    updates['public_groups/$gid'] = null;
  } else {
    final g = GroupInfo.fromValue(gid, (await db.ref('groups/$gid').get()).value);
    updates['public_groups/$gid'] = {
      'name': g.name,
      'description': g.description,
      'ownerUid': g.ownerUid,
    };
  }
  if (!isPrivate) {
    final snap = await db.ref('join_requests/$gid').get();
    final raw = snap.value;
    if (raw is Map) {
      for (final uid in raw.keys) {
        updates['join_requests/$gid/$uid'] = null;
      }
    }
  }
  await db.ref().update(updates);
}

/// إزالة عضو من الجروب ومن قائمة «جروباته»
Future<void> removeMember(String gid, String uid) async {
  if (!await removeMemberOnServer(gid, uid)) throw Exception('تعذّر إزالة العضو من الخادم');
  await FirebaseDatabase.instance.ref().update({
    'group_members/$gid/$uid': null,
    'user_groups/$uid/$gid': null,
  });
}

/// تغيير دور عضو: 'admin' للمشرف أو 'member' لعضو عادي
Future<void> setMemberRole(String gid, String uid, String role) async {
  if (!await setMemberRoleOnServer(gid, uid, role)) throw Exception('تعذّر تغيير الدور على الخادم');
  await FirebaseDatabase.instance
      .ref('group_members/$gid/$uid/role')
      .set(role);
}

/// كتم عضو لمدة معينة (يُخزَّن وقت انتهاء الكتم بالميلي ثانية)
Future<void> muteMember(String gid, String uid, Duration duration) {
  final until = DateTime.now().add(duration).millisecondsSinceEpoch;
  return FirebaseDatabase.instance.ref('group_mutes/$gid/$uid').set(until);
}

/// فك كتم عضو
Future<void> unmuteMember(String gid, String uid) {
  return FirebaseDatabase.instance.ref('group_mutes/$gid/$uid').remove();
}

/// مغادرة الجروب
Future<void> leaveGroup(String gid) async {
  leaveGroupOnServer(gid);
  // التثبيت الشخصي للجروب يُلغى عند المغادرة حتى لا يحسب من الحد
  await FirebaseDatabase.instance
      .ref('user_pins/$_myUid/$gid')
      .remove()
      .catchError((_) {});
  await removeMember(gid, _myUid);
}

/// حذف الجروب بكل بياناته (للمالك).
/// الحذف على خطوات مرتبة: قواعد Firebase تتحقق من ملكية الجروب عبر
/// groups/$gid، لذلك يُحذف الجروب نفسه آخراً. وعند الرفض تظهر الخطوة المرفوضة.
Future<void> deleteGroup(String gid) async {
  final db = FirebaseDatabase.instance;
  final group =
      GroupInfo.fromValue(gid, (await db.ref('groups/$gid').get()).value);
  // القواعد تمنع حذف الجروب المثبّت من الإدارة. نتحقق قبل أي حذف
  // حتى لا تُمسح رسائله ثم يفشل حذف الجروب نفسه
  if (group.pinned) {
    throw 'هذا الجروب مثبّت من الإدارة ولا يمكن حذفه';
  }
  // الخادم أولاً: يحذف الرسائل والأعضاء، فإن فشل لا تُحذف بيانات الواجهة
  if (!await deleteGroupOnServer(gid)) throw 'تعذر حذف الجروب من الخادم';
  final members = (await db.ref('group_members/$gid').get()).value;
  final hasIndex = group.code.isNotEmpty &&
      (await db.ref('group_codes/${group.code}').get()).value == gid;

  Future<void> step(String label, Map<String, Object?> paths) async {
    try {
      await db.ref().update(paths);
    } on FirebaseException catch (e) {
      throw 'تعذر حذف $label (${e.code})';
    }
  }

  if (members is Map && members.isNotEmpty) {
    await step('الجروب من قوائم الأعضاء', {
      for (final uid in members.keys) 'user_groups/$uid/$gid': null,
    });
  }
  if (hasIndex) await step('رقم الجروب', {'group_codes/${group.code}': null});
  await step('الرسائل', {'group_messages/$gid': null});
  await step('الاستطلاعات', {'group_polls/$gid': null});
  await step('حالة الكتابة', {'group_typing/$gid': null});
  await step('قائمة المحظورين', {'group_banned/$gid': null});
  await step('الأعضاء', {'group_members/$gid': null});
  await step('الفهرس العام', {'public_groups/$gid': null});
  await step('الجروب', {'groups/$gid': null});
}

/// نافذة إنشاء جروب جديد (existing = null) أو تعديل جروب موجود.
/// تعيد true عند نجاح الحفظ.
/// allowPin: خيار التثبيت للجميع، لأدمن التطبيق من لوحة الأدمن فقط
Future<bool> showGroupEditor(BuildContext context,
    {GroupInfo? existing, bool allowPin = false}) async {
  final nameC = TextEditingController(text: existing?.name ?? '');
  final descC = TextEditingController(text: existing?.description ?? '');
  final welcomeC = TextEditingController(text: existing?.welcome ?? '');
  final rulesC = TextEditingController(text: existing?.rules ?? '');
  bool pinned = existing?.pinned ?? false;
  // التصنيف: يُختار عند الإنشاء فقط
  String category = existing?.category ?? kDefaultCategory;
  final messenger = ScaffoldMessenger.of(context);

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'إنشاء جروب' : 'تعديل الجروب'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameC,
                  maxLength: 40,
                  decoration: const InputDecoration(labelText: 'اسم الجروب'),
                ),
                TextField(
                  controller: descC,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'وصف الجروب (اختياري)',
                  ),
                ),
                TextField(
                  controller: welcomeC,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'رسالة ترحيب للأعضاء الجدد (اختياري)',
                  ),
                ),
                TextField(
                  controller: rulesC,
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'قواعد الجروب (اختياري)',
                  ),
                ),
                const SizedBox(height: 8),
                if (existing == null)
                  CategoryPicker(
                    selected: category,
                    onChanged: (id) => setLocal(() => category = id),
                  )
                else
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'التصنيف: ${categoryLabel(category)}',
                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ),
                const SizedBox(height: 8),
                if (allowPin) SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تثبيت من الإدارة'),
                  subtitle: Text(
                    pinned
                        ? 'يظهر لكل المستخدمين ولا يستطيع أحد إلغاء تثبيته'
                        : 'جروب عادي، يجده المستخدمون بالبحث',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: pinned,
                  onChanged: (v) => setLocal(() => pinned = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (nameC.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: Text(existing == null ? 'إنشاء' : 'حفظ'),
            ),
          ],
        ),
      ),
    ),
  );

  if (ok != true) return false;

  final name = nameC.text.trim();
  final desc = descC.text.trim();
  final welcome = welcomeC.text.trim();
  final rules = rulesC.text.trim();

  try {
    final db = FirebaseDatabase.instance;
    if (existing == null) {
      final ref = db.ref('groups').push();
      final code = generateGroupCode();
      await ref.set({
        'name': name,
        'description': desc,
        'pinned': pinned,
        'ownerUid': _myUid,
        'code': code,
        'createdAt': ServerValue.timestamp,
        if (welcome.isNotEmpty) 'welcome': welcome,
        if (rules.isNotEmpty) 'rules': rules,
        'category': category,
      });
      // المالك يصبح عضواً ليستطيع الكتابة، ثم تُسجل الفهارس
      await db.ref().update({
        'group_members/${ref.key}/$_myUid': {
          'role': 'admin',
          'joinedAt': ServerValue.timestamp,
        },
        'user_groups/$_myUid/${ref.key}': true,
        'group_codes/$code': ref.key,
        // الجروب يُنشأ عاماً افتراضياً، فيُسجَّل في فهرس الجروبات العامة
        'public_groups/${ref.key}': {
          'name': name,
          'description': desc,
          'ownerUid': _myUid,
          'category': category,
        },
        if (pinned) 'pinned_groups/${ref.key}': true,
      });
      syncGroupToServer(ref.key!, name, desc, _myUid);
    } else {
      syncGroupToServer(existing.id, name, desc, existing.ownerUid);
      await db.ref().update({
        'groups/${existing.id}/name': name,
        'groups/${existing.id}/description': desc,
        'groups/${existing.id}/welcome': welcome.isEmpty ? null : welcome,
        'groups/${existing.id}/rules': rules.isEmpty ? null : rules,
        if (allowPin) 'groups/${existing.id}/pinned': pinned,
        if (allowPin) 'pinned_groups/${existing.id}': pinned ? true : null,
        // الفهرس العام يحمل الاسم والوصف، ويُحدَّث فقط إن كان الجروب عاماً
        if (!existing.isPrivate) 'public_groups/${existing.id}/name': name,
        if (!existing.isPrivate)
          'public_groups/${existing.id}/description': desc,
      });
    }
    return true;
  } on FirebaseException catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('تعذر الحفظ: ${e.message ?? e.code}')),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
  }
  return false;
}

/// أيقونة الجروب: صورته من group_avatars/<gid> إن وُجدت، وإلا أيقونة افتراضية
class GroupAvatar extends StatefulWidget {
  final String? gid;
  final double radius;

  const GroupAvatar({super.key, this.gid, this.radius = 20});

  @override
  State<GroupAvatar> createState() => _GroupAvatarState();
}

class _GroupAvatarState extends State<GroupAvatar> {
  Stream<Object?>? _stream;

  // صورة الجروب محفوظة على الجهاز وتظهر فوراً
  Stream<Object?>? _open(String? gid) => (gid == null || gid.isEmpty)
      ? null
      : LocalStore.watch('group_avatars/$gid');

  @override
  void initState() {
    super.initState();
    _stream = _open(widget.gid);
  }

  @override
  void didUpdateWidget(GroupAvatar old) {
    super.didUpdateWidget(old);
    if (old.gid != widget.gid) _stream = _open(widget.gid);
  }

  Widget _icon(BuildContext context) {
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      child: Icon(
        Icons.groups,
        size: widget.radius * 1.1,
        color: Theme.of(context).colorScheme.onSecondaryContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream;
    if (stream == null) return _icon(context);
    final gid = widget.gid!;
    return StreamBuilder<Object?>(
      stream: stream,
      builder: (context, snap) {
        final v = snap.connectionState == ConnectionState.active
            ? snap.data
            : LocalStore.peek('group_avatars/$gid');
        final image = avatarProvider(v is String ? v : null);
        if (image == null) return _icon(context);
        return CircleAvatar(radius: widget.radius, backgroundImage: image);
      },
    );
  }
}

/// سطر جروب يُحمَّل بمعرّفه، ويختفي إن كان الجروب محذوفاً
class GroupLiveTile extends StatefulWidget {
  final String gid;

  const GroupLiveTile({super.key, required this.gid});

  @override
  State<GroupLiveTile> createState() => _GroupLiveTileState();
}

class _GroupLiveTileState extends State<GroupLiveTile> {
  late final Stream<Object?> _stream =
      LocalStore.watch('groups/${widget.gid}');

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Object?>(
      stream: _stream,
      builder: (context, snap) {
        final v = snap.connectionState == ConnectionState.active
            ? snap.data
            : LocalStore.peek('groups/${widget.gid}');
        if (v == null) return const SizedBox.shrink();
        return GroupTile(group: GroupInfo.fromValue(widget.gid, v));
      },
    );
  }
}

/// سطر جروب في القوائم (الرئيسية والبحث)
class GroupTile extends StatelessWidget {
  final GroupInfo group;

  const GroupTile({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: GroupAvatar(gid: group.id),
      title: Row(
        children: [
          Flexible(
            child: NameWithBadge(
              name: group.shownName,
              verified: group.verified,
              style: const TextStyle(fontSize: 16),
            ),
          ),
          if (group.pinned) ...[
            const SizedBox(width: 4),
            Icon(Icons.push_pin, size: 14, color: Colors.grey.shade600),
          ],
        ],
      ),
      subtitle: StreamBuilder<DatabaseEvent>(
        // مسودة الجروب تظهر بدل عدد الأعضاء
        stream: FirebaseDatabase.instance
            .ref('drafts/${FirebaseAuth.instance.currentUser?.uid ?? ''}/${group.id}')
            .onValue,
        builder: (context, dSnap) {
          final dv = dSnap.data?.snapshot.value;
          final draft = dv is Map && dv['text'] is String ? dv['text'] as String : '';
          return StreamBuilder<Object?>(
            stream: LocalStore.watch('group_members/${group.id}'),
            builder: (context, snap) {
              if (draft.trim().isNotEmpty) return draftLine(draft);
              final v = snap.data ??
                  LocalStore.peek('group_members/${group.id}');
              final count = v is Map ? v.length : 0;
              return Text('$count عضو', style: const TextStyle(fontSize: 12));
            },
          );
        },
      ),
      onTap: () => openGroup(context, group.id),
      trailing: UnreadBadge(id: 'g:${group.id}'),
      onLongPress: () => showPersonalPinSheet(
        context,
        isChat: false,
        id: group.id,
        adminPinned: group.pinned,
      ),
    );
  }
}
