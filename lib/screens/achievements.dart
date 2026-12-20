import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'profile_widgets.dart';

/// تعريف إنجاز واحد. [goal] عدد المتابعين المطلوب إن كان الإنجاز عددياً
class Achievement {
  const Achievement(this.id, this.title, this.hint, this.icon, this.color,
      {this.goal});

  final String id;
  final String title;
  final String hint;
  final IconData icon;
  final Color color;
  final int? goal;
}

/// أي معرّف جديد هنا يُضاف أيضاً لقاعدة achievements في قواعد قاعدة البيانات
const List<Achievement> kAchievements = [
  Achievement('first_message', 'أول رسالة', 'أرسل أول رسالة لك',
      Icons.chat_bubble_rounded, Color(0xFF4D9BE6)),
  Achievement('first_group', 'أول جروب', 'انضم إلى أول جروب',
      Icons.groups_rounded, Color(0xFF2EAD8F)),
  Achievement('first_follower', 'أول متابع', 'احصل على أول متابع',
      Icons.person_add_alt_1_rounded, Color(0xFF7C6CF2), goal: 1),
  Achievement('followers_10', '10 متابعين', 'صل إلى 10 متابعين',
      Icons.star_rounded, Color(0xFFE68A4D), goal: 10),
  Achievement('followers_100', '100 متابع', 'صل إلى 100 متابع',
      Icons.local_fire_department_rounded, Color(0xFFE6566A), goal: 100),
  Achievement('followers_1000', '1000 متابع', 'صل إلى 1000 متابع',
      Icons.emoji_events_rounded, Color(0xFFD4A017), goal: 1000),
  Achievement('member_year', 'عام معنا', 'أكمل سنة على AYSOPP',
      Icons.cake_rounded, Color(0xFFB45CD6)),
];

String? get _me => FirebaseAuth.instance.currentUser?.uid;

// ما تأكدنا من تسجيله في هذه الجلسة، حتى لا نقرأ القاعدة مع كل رسالة
final Set<String> _done = {};

/// يسجّل إنجازاً لحسابي مرة واحدة فقط. الفشل يُتجاهل
Future<void> unlockAchievement(String id) async {
  final me = _me;
  if (me == null || !_done.add('$me/$id')) return;
  try {
    final ref = FirebaseDatabase.instance.ref('achievements/$me/$id');
    if (!(await ref.get()).exists) await ref.set(ServerValue.timestamp);
  } catch (_) {
    _done.remove('$me/$id');
  }
}

/// يفحص الإنجازات المستحقة من بيانات حسابي الحالية
Future<void> syncAchievements() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;
  final db = FirebaseDatabase.instance;
  try {
    final followers = (await db.ref('followers/${user.uid}').get()).value;
    final count = followers is Map ? followers.length : 0;
    for (final a in kAchievements) {
      final goal = a.goal;
      if (goal != null && count >= goal) await unlockAchievement(a.id);
    }
    if ((await db.ref('user_groups/${user.uid}').get()).exists) {
      await unlockAchievement('first_group');
    }
    final created = user.metadata.creationTime;
    if (created != null && DateTime.now().difference(created).inDays >= 365) {
      await unlockAchievement('member_year');
    }
  } catch (_) {}
}

/// بطاقة الشارات في الملف الشخصي.
/// صاحب الحساب يرى المقفلة أيضاً، والزائر يرى المكتسبة فقط
class AchievementsCard extends StatefulWidget {
  const AchievementsCard({super.key, required this.uid});

  final String uid;

  @override
  State<AchievementsCard> createState() => _AchievementsCardState();
}

class _AchievementsCardState extends State<AchievementsCard> {
  late final Stream<DatabaseEvent> _stream =
      FirebaseDatabase.instance.ref('achievements/${widget.uid}').onSaved;

  bool get _isMe => widget.uid == _me;

  @override
  void initState() {
    super.initState();
    if (_isMe) syncAchievements();
  }

  void _details(Achievement a, int? time) {
    var status = 'لم يُفتح بعد';
    if (time != null) {
      final d = DateTime.fromMillisecondsSinceEpoch(time);
      status = 'حصل عليها في ${d.year}/${d.month}/${d.day}';
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Medal(achievement: a, unlocked: time != null, size: 76),
                const SizedBox(height: 14),
                Text(a.title,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text(a.hint, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Text(status,
                    style: TextStyle(
                        fontSize: 12.5, color: Theme.of(ctx).hintColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(Achievement a, int? time) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _details(a, time),
      child: SizedBox(
        width: 82,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              _Medal(achievement: a, unlocked: time != null, size: 52),
              const SizedBox(height: 8),
              Text(
                a.title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: time != null ? null : Theme.of(context).hintColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(Map<String, int> earned) {
    // المكتسبة أولاً ثم المقفلة
    final list = [
      ...kAchievements.where((a) => earned.containsKey(a.id)),
      if (_isMe) ...kAchievements.where((a) => !earned.containsKey(a.id)),
    ];
    if (list.isEmpty) return const SizedBox.shrink();
    final total = kAchievements.where((a) => earned.containsKey(a.id)).length;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    const Icon(Icons.military_tech_rounded,
                        color: Color(0xFFD4A017), size: 22),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text('الإنجازات',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Text(
                      _isMe ? '$total / ${kAchievements.length}' : '$total',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                          fontSize: 12.5, color: Theme.of(context).hintColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final a in list) _item(a, earned[a.id])],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _stream,
      builder: (context, snap) {
        final earned = <String, int>{};
        final v = snap.data?.snapshot.value;
        if (v is Map) {
          v.forEach((key, value) {
            if (value is num) earned['$key'] = value.toInt();
          });
        }
        return AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: snap.hasData ? _card(earned) : const SizedBox.shrink(),
        );
      },
    );
  }
}

/// دائرة الشارة: متدرجة بلونها إن كانت مكتسبة، ورمادية بقفل إن لم تكن
class _Medal extends StatelessWidget {
  const _Medal(
      {required this.achievement, required this.unlocked, required this.size});

  final Achievement achievement;
  final bool unlocked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = achievement.color;
    final hint = Theme.of(context).hintColor;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: unlocked ? null : hint.withValues(alpha: 0.12),
        gradient: unlocked
            ? LinearGradient(
                colors: [color.withValues(alpha: 0.75), color],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              )
            : null,
        boxShadow: unlocked
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.30),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        unlocked ? achievement.icon : Icons.lock_rounded,
        color: unlocked ? Colors.white : hint,
        size: size * 0.46,
      ),
    );
  }
}
