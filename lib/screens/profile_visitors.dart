import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'skeleton.dart';
import 'unread.dart' show ServerClock;
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// مدة بقاء الزيارة في السجل
const Duration kVisitLifetime = Duration(days: 30);

String get _me => currentUserId()!;

/// سجل الزيارات مفعّل افتراضياً، ويُكتب false عند إيقافه.
/// الإيقاف متبادل: لا أظهر في سجلات الآخرين ولا أرى من زارني.
DatabaseReference visitPrivacyRef() =>
    FirebaseDatabase.instance.ref('visit_privacy/$_me');

/// يسجّل زيارتي لملف مستخدم آخر. الفشل يُتجاهل حتى لا يزعج التصفح
Future<void> recordProfileVisit(String uid) async {
  try {
    final db = FirebaseDatabase.instance;
    final me = _me;
    if (uid == me) return;
    if ((await visitPrivacyRef().get()).value == false) return;
    // من حظرته لا يصله أثر مني
    if ((await db.ref('blocks/$me/$uid').get()).exists) return;
    await db
        .ref('profile_visitors/$uid/$me')
        .set({'time': ServerValue.timestamp});
  } catch (_) {}
}

/// عنصر غير مرئي يسجّل الزيارة مرة واحدة عند فتح الملف
class VisitRecorder extends StatefulWidget {
  const VisitRecorder({super.key, required this.uid});

  final String uid;

  @override
  State<VisitRecorder> createState() => _VisitRecorderState();
}

class _VisitRecorderState extends State<VisitRecorder> {
  @override
  void initState() {
    super.initState();
    recordProfileVisit(widget.uid);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// «منذ 5 دقائق»، وبعد أسبوع يظهر التاريخ
String visitTimeText(int time) {
  final d = Duration(milliseconds: ServerClock.now() - time);
  if (d.inMinutes < 1) return 'الآن';
  if (d.inMinutes < 60) return 'قبل ${d.inMinutes} دقيقة';
  if (d.inHours < 24) return 'قبل ${d.inHours} ساعة';
  if (d.inDays < 7) return 'قبل ${d.inDays} يوم';
  final date = DateTime.fromMillisecondsSinceEpoch(time);
  return '${date.year}/${date.month}/${date.day}';
}

class ProfileVisitorsScreen extends StatefulWidget {
  const ProfileVisitorsScreen({super.key});

  @override
  State<ProfileVisitorsScreen> createState() => _ProfileVisitorsScreenState();
}

class _ProfileVisitorsScreenState extends State<ProfileVisitorsScreen> {
  final DatabaseReference _ref =
      FirebaseDatabase.instance.ref('profile_visitors/$_me');
  // يُنشأ من جديد عند إعادة تفعيل السجل
  late Stream<DatabaseEvent> _visits = _ref.onSaved;
  late final Stream<DatabaseEvent> _privacy = visitPrivacyRef().onSaved;

  // الأحدث أولاً، مع حذف ما تجاوز مدة البقاء
  List<({String uid, int time})> _parse(Object? v) {
    final list = <({String uid, int time})>[];
    if (v is! Map) return list;
    final oldest = ServerClock.now() - kVisitLifetime.inMilliseconds;
    v.forEach((key, value) {
      final time = value is Map ? value['time'] : null;
      if (time is! num) return;
      if (time < oldest) {
        _ref.child('$key').remove().catchError((_) {});
      } else {
        list.add((uid: '$key', time: time.toInt()));
      }
    });
    list.sort((a, b) => b.time.compareTo(a.time));
    return list;
  }

  Future<void> _clear() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسح السجل'),
        content: const Text('ستُحذف قائمة زوارك الحالية نهائياً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _ref.remove().catchError((_) {
      messenger
          .showSnackBar(const SnackBar(content: Text('تعذر مسح السجل')));
    });
  }

  Widget _message(IconData icon, String text) {
    final hint = Theme.of(context).hintColor;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: hint),
            const SizedBox(height: 14),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: hint, height: 1.7)),
          ],
        ),
      ),
    );
  }

  Widget _visitorTile(({String uid, int time}) visit) {
    final scheme = Theme.of(context).colorScheme;
    return UserLive(
      key: ValueKey(visit.uid),
      uid: visit.uid,
      builder: (context, u) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Material(
          color: scheme.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: UserAvatar(user: u, radius: 24),
            title: NameWithBadge(
              name: u.shownName,
              verified: u.verified, goldVerified: u.goldVerified,
              tier: u.tier,
              badgeHidden: u.badgeHidden,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(visitTimeText(visit.time),
                style: const TextStyle(fontSize: 12)),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
            onTap: () => openUserProfile(context, visit.uid),
          ),
        ),
      ),
    );
  }

  Widget _list() {
    return StreamBuilder<DatabaseEvent>(
      stream: _visits,
      builder: (context, snap) {
        if (snap.hasError) {
          return _message(Icons.cloud_off_rounded, 'تعذر تحميل الزوار');
        }
        if (!snap.hasData) return const SkeletonList();
        final list = _parse(snap.data!.snapshot.value);
        if (list.isEmpty) {
          return _message(
              Icons.visibility_outlined, 'لم يزر ملفك أحد بعد');
        }
        return ListView.builder(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom + 16),
          itemCount: list.length,
          itemBuilder: (context, i) => _visitorTile(list[i]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: const Text('زوار الملف الشخصي',
              style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: 'مسح السجل',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _clear,
            ),
          ],
        ),
        body: StreamBuilder<DatabaseEvent>(
          stream: _privacy,
          builder: (context, snap) {
            final enabled = snap.data?.snapshot.value != false;
            return Column(
              children: [
                SwitchListTile(
                  title: const Text('سجل الزيارات',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text(
                    'عند إيقافه لن تظهر في سجلات الآخرين، ولن ترى زوارك',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: enabled,
                  onChanged: (v) {
                    if (v) setState(() => _visits = _ref.onSaved);
                    visitPrivacyRef().set(v).catchError((_) {});
                  },
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: enabled
                        ? _list()
                        : _message(Icons.visibility_off_outlined,
                            'سجل الزيارات متوقف'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
