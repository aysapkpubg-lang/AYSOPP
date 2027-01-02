import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import '../chat_api/current_user.dart';
import '../data/local_store.dart';
import '../chat_api/chat_stream.dart';
import '../chat_api/streak_api.dart';
import 'package:flutter/material.dart';

/// نظام الستريك (على طريقة تيك توك) للمحادثات الخاصة والجروبات.
///
/// - المحادثة الخاصة والجروب بنفس القاعدة. الستريك يعمل تلقائياً ويظهر بعد 3 أيام متتالية.
///   والمطور يستطيع إظهار الستريك لأي محادثة (خاصة أو جروب) فوراً عبر:
///   streak_allow/{chatId} = true
/// - في المحادثة يكتمل اليوم عندما يرسل الطرفان، وفي الجروب عندما يرسل عضوان مختلفان (kStreakDayQuorum).
/// - الأيام نوافذ ثابتة طول كل منها 24 ساعة تبدأ من لحظة بدء الستريك (s).
/// - اليوم يكتمل فيزيد العدّاد (c).
/// - إن انتهت نافذة دون اكتمالها ينقطع الستريك ويبدأ من جديد عند أول رسالة.
/// - تظهر شعلة 🔥 بالعدد من 3 أيام، وتظهر ساعة رملية عند بقاء 4 ساعات أو أقل.
///
/// البيانات في chat_streaks/{chatId}:
///   s: وقت بداية الستريك الحالي (مللي ثانية، بوقت الخادم)
///   c: عدد الأيام المكتملة
///   a: {uid: رقم النافذة التي أرسل فيها آخر رسالة}
/// لا تحتاج Cloud Functions: يُحسب كل شيء عند الإرسال وعند العرض.

const int kStreakDayMs = 24 * 60 * 60 * 1000;
const int kStreakMinShown = 3;
const int kStreakWarnMs = 4 * 60 * 60 * 1000;

/// عدد الأعضاء المختلفين الذين يلزم أن يرسلوا داخل النافذة ليكتمل اليوم في الجروب
const int kStreakDayQuorum = 2;

/// مسار تفعيل الستريك لجروب معين. يكتبه المطور من لوحة التحكم
String streakAllowPath(String chatId) => 'streak_allow/$chatId';

/// ساعة الخادم. التسجيل يستخدم وقت الخادم الحقيقي، والعرض يستخدم تقديره.
class StreakClock {
  static int _offset = 0;
  static bool _started = false;

  static void ensure() {
    if (_started) return;
    _started = true;
    FirebaseDatabase.instance.ref('.info/serverTimeOffset').onSaved.listen((e) {
      final v = e.snapshot.value;
      if (v is num) _offset = v.toInt();
    }, onError: (_) {});
  }

  /// تقدير وقت الخادم محلياً (لعرض الشارة فقط، فلا اتصال عند كل إعادة بناء)
  static int now() => DateTime.now().millisecondsSinceEpoch + _offset;

  /// وقت الخادم الحقيقي: يكتب ServerValue.timestamp في server_time/{uid}
  /// ثم يقرأه، فلا يتأثر بضبط ساعة الجهاز ولا بفرق التوقيت.
  /// إن تعذر الاتصال يرجع إلى التقدير المحلي.
  static Future<int> serverNow() async {
    ensure();
    final uid = currentUserId();
    if (uid != null) {
      try {
        final ref = FirebaseDatabase.instance.ref('server_time/$uid');
        await ref.set(ServerValue.timestamp).timeout(const Duration(seconds: 5));
        final snap = await ref.get().timeout(const Duration(seconds: 5));
        final v = snap.value;
        if (v is num) return v.toInt();
      } catch (_) {}
    }
    return now();
  }
}

/// حالة الستريك كما هي مخزّنة، مع دوال تحسب منها ما يُعرض
class StreakState {
  final int start;
  final int count;
  final Map<String, int> sent;

  const StreakState({
    required this.start,
    required this.count,
    required this.sent,
  });

  static StreakState? from(Object? v) {
    if (v is! Map) return null;
    final s = v['s'];
    final c = v['c'];
    if (s is! num || c is! num) return null;
    final a = <String, int>{};
    final raw = v['a'];
    if (raw is Map) {
      raw.forEach((k, val) {
        if (val is num) a[k.toString()] = val.toInt();
      });
    }
    return StreakState(start: s.toInt(), count: c.toInt(), sent: a);
  }

  /// رقم النافذة (اليوم) الحالية منذ بداية الستريك
  int dayIndex(int nowMs) =>
      nowMs <= start ? 0 : (nowMs - start) ~/ kStreakDayMs;

  /// الستريك حيّ ما دامت النافذة الحالية هي المنتظرة أو آخر مكتملة
  bool alive(int nowMs) => dayIndex(nowMs) <= count;

  /// اكتمل اليوم الحالي
  bool doneToday(int nowMs) => dayIndex(nowMs) < count;

  /// عدد الأعضاء المختلفين الذين أرسلوا داخل النافذة الحالية
  int sendersToday(int nowMs) {
    if (doneToday(nowMs)) return kStreakDayQuorum;
    final w = dayIndex(nowMs);
    return sent.values.where((x) => x == w).length;
  }

  /// هل أرسل هذا المستخدم في اليوم الحالي (أو اكتمل اليوم أصلاً)
  bool sentToday(String uid, int nowMs) =>
      doneToday(nowMs) || sent[uid] == dayIndex(nowMs);

  /// الوقت المتبقي لانتهاء النافذة الحالية
  int remainingMs(int nowMs) =>
      start + (dayIndex(nowMs) + 1) * kStreakDayMs - nowMs;

  /// قارب على الانقطاع: اليوم لم يكتمل وبقي القليل
  bool warn(int nowMs) =>
      alive(nowMs) && !doneToday(nowMs) && remainingMs(nowMs) <= kStreakWarnMs;

  bool visible(int nowMs) => alive(nowMs) && count >= kStreakMinShown;
}

/// يُستدعى بعد نجاح إرسال رسالة في محادثة خاصة أو جروب.
/// المعاملة تمنع سباق الأعضاء، والقواعد تتحقق أيضاً من العضوية.
Future<void> recordStreakMessage({
  required String chatId,
  required String myUid,
}) async {

  // وقت الخادم الحقيقي لا ساعة الجهاز، فيتفق الأعضاء على حدود الأيام
  final now = await StreakClock.serverNow();
  final ref = FirebaseDatabase.instance.ref('chat_streaks/$chatId');
  try {
    await ref.runTransaction((value) {
      final st = StreakState.from(value);
      // لا ستريك، أو انقطع: يبدأ ستريك جديد بهذه الرسالة
      if (st == null || !st.alive(now)) {
        return Transaction.success({
          's': now,
          'c': 0,
          'a': {myUid: 0},
        });
      }
      final w = st.dayIndex(now);
      // اليوم الحالي اكتمل مسبقاً: لا شيء يتغيّر
      if (w < st.count) return Transaction.abort();
      final before = st.sendersToday(now);
      final a = Map<String, int>.from(st.sent)..[myUid] = w;
      final after = a.values.where((x) => x == w).length;
      // يزيد العدّاد لحظة وصول عدد المرسلين في النافذة إلى الحد المطلوب
      final count = (before < kStreakDayQuorum && after >= kStreakDayQuorum)
          ? st.count + 1
          : st.count;
      return Transaction.success({'s': st.start, 'c': count, 'a': a});
    });
  } catch (_) {
    // الستريك ميزة إضافية: فشلها لا يعطّل الإرسال
  }
}

String _fmt(int ms) {
  final total = ms < 0 ? 0 : ms;
  final h = total ~/ Duration.millisecondsPerHour;
  final m = (total % Duration.millisecondsPerHour) ~/ Duration.millisecondsPerMinute;
  if (h <= 0) return '$m دقيقة';
  return '$h ساعة و$m دقيقة';
}

/// شعلة بتدرج لوني. عند التحذير تخفت قليلاً
Widget _flame(double size, {bool dim = false}) {
  return ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: dim
          ? const [Color(0xFFE08A3C), Color(0xFFFFC46B)]
          : const [Color(0xFFFF3D00), Color(0xFFFF9100), Color(0xFFFFD54F)],
    ).createShader(r),
    child: Icon(Icons.local_fire_department_rounded,
        size: size, color: Colors.white),
  );
}

/// شارة الستريك بجانب اسم المحادثة: شعلة + العدد، وساعة رملية عند قرب الانقطاع.
/// في الخاص تظهر تلقائياً بعد 3 أيام. في الجروب تظهر فقط إذا فعّلها المطور.
/// otherUid للخاص، وتتركه null في الجروب.
class StreakBadge extends StatefulWidget {
  final String chatId;
  final String myUid;
  final String? otherUid;
  final double size;

  const StreakBadge({
    super.key,
    required this.chatId,
    required this.myUid,
    this.otherUid,
    this.size = 18,
  });

  @override
  State<StreakBadge> createState() => _StreakBadgeState();
}

class _StreakBadgeState extends State<StreakBadge> {
  // المحادثة الخاصة تقرأ من الخادم، والجروب يبقى على Firebase
  bool get _isPrivate => widget.otherUid != null;
  Map<String, dynamic>? _serverData;
  StreamSubscription<Map<String, dynamic>>? _serverSub;
  late final Stream<DatabaseEvent> _allowStream =
      FirebaseDatabase.instance.ref(streakAllowPath(widget.chatId)).onSaved;
  late final Stream<DatabaseEvent> _stream =
      FirebaseDatabase.instance.ref('chat_streaks/${widget.chatId}').onSaved;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    StreakClock.ensure();
    if (_isPrivate) {
      _loadServer();
      _serverSub = ChatStream.streakEvents.listen((e) {
        if (e['chatId'] == widget.chatId) _loadServer();
      });
    }
    // تحديث الحالة كل دقيقة (الساعة الرملية والانقطاع)
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _serverSub?.cancel();
    super.dispose();
  }

  // جلب حالة السلسلة من الخادم (للمحادثة الخاصة)
  void _loadServer() {
    fetchStreak(widget.otherUid!).then((d) {
      if (mounted) setState(() => _serverData = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isPrivate) return _serverBody(context);
    // تظهر الشارة تلقائياً حسب الأيام، ويستطيع المطور إظهارها لأي محادثة (خاصة أو جروب)
    return StreamBuilder<DatabaseEvent>(
      stream: _allowStream,
      builder: (context, allowSnap) {
        final forced = allowSnap.data?.snapshot.value == true;
        return _streamBody(context, forced);
      },
    );
  }

  // المحادثة الخاصة: الحالة من الخادم، بنفس قواعد الظهور والعرض
  Widget _serverBody(BuildContext context) {
    final d = _serverData;
    final forced = d?['allow'] == true;
    final st = d == null || d['s'] == null
        ? null
        : StreakState.from({'s': d['s'], 'c': d['c'], 'a': d['a']});
    final now = StreakClock.now();
    final show = st != null && (st.visible(now) || (forced && st.alive(now)));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: anim, child: child),
      ),
      child: !show
          ? const SizedBox.shrink(key: ValueKey('none'))
          : _badge(context, st!, now),
    );
  }

  Widget _streamBody(BuildContext context, bool forced) {
    return StreamBuilder<DatabaseEvent>(
      stream: _stream,
      builder: (context, snap) {
        final st = StreakState.from(snap.data?.snapshot.value);
        final now = StreakClock.now();
        final show = st != null && (st.visible(now) || (forced && st.alive(now)));
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: anim, child: child),
          ),
          child: !show
              ? const SizedBox.shrink(key: ValueKey('none'))
              : _badge(context, st, now),
        );
      },
    );
  }

  Widget _badge(BuildContext context, StreakState st, int now) {
    final warn = st.warn(now);
    return InkWell(
      key: ValueKey('streak_${st.count}_$warn'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => showStreakSheet(
        context,
        st: st,
        myUid: widget.myUid,
        otherUid: widget.otherUid,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _flame(widget.size, dim: warn),
            const SizedBox(width: 1),
            Text(
              '${st.count}',
              style: TextStyle(
                fontSize: widget.size * 0.78,
                fontWeight: FontWeight.w800,
                color: warn ? const Color(0xFFFFB74D) : const Color(0xFFFF9100),
              ),
            ),
            if (warn) ...[
              const SizedBox(width: 2),
              Icon(Icons.hourglass_bottom_rounded,
                  size: widget.size * 0.78, color: const Color(0xFFFFB74D)),
            ],
          ],
        ),
      ),
    );
  }
}

/// شعار الستريك: شعلة متدرجة ترسم بالكود، وعدد الأيام في وسطها
class StreakLogo extends StatelessWidget {
  final int days;
  final double size;
  final bool dim;

  const StreakLogo({
    super.key,
    required this.days,
    this.size = 64,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = dim
        ? const [Color(0xFFE08A3C), Color(0xFFFFC46B)]
        : const [Color(0xFFFF3D00), Color(0xFFFF9100), Color(0xFFFFD54F)];
    final digits = '$days'.length;
    final fontSize = size * (digits >= 3 ? 0.24 : digits == 2 ? 0.32 : 0.40);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _StreakFlamePainter(colors),
          ),
          Padding(
            padding: EdgeInsets.only(top: size * 0.22),
            child: Text(
              '$days',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                height: 1,
                shadows: const [
                  Shadow(
                    color: Color(0x66000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakFlamePainter extends CustomPainter {
  final List<Color> colors;

  _StreakFlamePainter(this.colors);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final path = Path()
      ..moveTo(w * 0.50, h * 0.02)
      ..cubicTo(w * 0.66, h * 0.24, w * 0.98, h * 0.40, w * 0.96, h * 0.70)
      ..cubicTo(w * 0.94, h * 0.92, w * 0.74, h * 0.99, w * 0.50, h * 0.99)
      ..cubicTo(w * 0.26, h * 0.99, w * 0.06, h * 0.92, w * 0.04, h * 0.70)
      ..cubicTo(w * 0.02, h * 0.46, w * 0.30, h * 0.30, w * 0.50, h * 0.02)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: colors,
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _StreakFlamePainter old) => old.colors != colors;
}

/// نافذة تفاصيل الستريك. في الخاص تُظهر حال كل طرف، وفي الجروب عدد من أرسلوا اليوم
Future<void> showStreakSheet(
  BuildContext context, {
  required StreakState st,
  required String myUid,
  String? otherUid,
}) {
  final now = StreakClock.now();
  final done = st.doneToday(now);
  final remaining = _fmt(st.remainingMs(now));
  final warn = st.warn(now);
  final need = otherUid == null ? 'عضوان مختلفان' : 'الطرفان';

  Widget row(String who, bool sent) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              sent ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 20,
              color: sent ? const Color(0xFF2EAD8F) : Colors.grey,
            ),
            const SizedBox(width: 10),
            Text(who),
            const Spacer(),
            Text(
              sent ? 'أرسل اليوم' : 'لم يرسل بعد',
              style: TextStyle(
                  fontSize: 12, color: sent ? const Color(0xFF2EAD8F) : Colors.grey),
            ),
          ],
        ),
      );

  Widget groupRow() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.groups_rounded, size: 20, color: Colors.grey),
            const SizedBox(width: 10),
            const Text('أعضاء أرسلوا اليوم'),
            const Spacer(),
            Text(
              '${st.sendersToday(now)} من $kStreakDayQuorum',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StreakLogo(days: st.count, size: 84, dim: warn),
              const SizedBox(height: 6),
              Text(
                '${st.count} يوم',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(otherUid == null ? 'ستريك الجروب' : 'ستريك المحادثة',
                  style: const TextStyle(color: Colors.grey, fontSize: 13)),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: otherUid == null
                    ? groupRow()
                    : Column(
                        children: [
                          row('أنت', st.sentToday(myUid, now)),
                          row('الطرف الآخر', st.sentToday(otherUid, now)),
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              Text(
                done
                    ? 'أنجزتم اليوم. يبدأ اليوم التالي بعد $remaining.'
                    : (warn
                        ? 'تنبيه: يبقى $remaining وينقطع الستريك. أرسلوا رسالة الآن.'
                        : 'يبقى $remaining لإنهاء هذا اليوم. يلزم أن يرسل $need.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: warn ? const Color(0xFFE08A3C) : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
