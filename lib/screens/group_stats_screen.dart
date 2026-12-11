import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// مفتاح اليوم بصيغة yyyy-MM-dd (يُرتَّب أبجدياً كما يُرتَّب زمنياً)
String statsDayKey(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// يُستدعى بعد كل رسالة يرسلها عضو: يزيد العدّاد الكلي وعدّاد اليوم،
/// ويسجّل المرسل ضمن نشطي اليوم. التتبع يبدأ من هذه اللحظة.
Future<void> recordGroupMessage(String gid, String uid) async {
  final day = statsDayKey(DateTime.now());
  try {
    await FirebaseDatabase.instance.ref().update({
      'group_stats/$gid/total': ServerValue.increment(1),
      'group_stats/$gid/days/$day/messages': ServerValue.increment(1),
      'group_stats/$gid/days/$day/senders/$uid': true,
    });
  } catch (_) {
    // فشل التتبع لا يؤثر على إرسال الرسالة
  }
}

class _Day {
  final int messages;
  final Set<String> senders;
  const _Day(this.messages, this.senders);
}

class _StatsData {
  final int total;
  final List<String> keys;
  final List<_Day> days;
  final Map<String, String> names;
  const _StatsData({
    required this.total,
    required this.keys,
    required this.days,
    required this.names,
  });
}

/// لوحة إحصائيات الجروب للمالك: الرسائل والأعضاء النشطون يومياً
class GroupStatsScreen extends StatefulWidget {
  const GroupStatsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupStatsScreen> createState() => _GroupStatsScreenState();
}

class _GroupStatsScreenState extends State<GroupStatsScreen> {
  static const int _windowDays = 14;
  late final Future<_StatsData> _future = _load();

  Future<_StatsData> _load() async {
    final db = FirebaseDatabase.instance;
    final gid = widget.groupId;
    final now = DateTime.now();
    final keys = List.generate(
      _windowDays,
      (i) => statsDayKey(now.subtract(Duration(days: _windowDays - 1 - i))),
    );

    final totalValue = (await db.ref('group_stats/$gid/total').get()).value;
    final daysSnap = await db
        .ref('group_stats/$gid/days')
        .orderByKey()
        .startAt(keys.first)
        .get();

    final byKey = <String, _Day>{};
    final raw = daysSnap.value;
    if (raw is Map) {
      for (final e in raw.entries) {
        final v = e.value;
        if (v is! Map) continue;
        final senders = v['senders'] is Map
            ? (v['senders'] as Map).keys.map((k) => '$k').toSet()
            : <String>{};
        final messages = v['messages'] is int ? v['messages'] as int : 0;
        byKey['${e.key}'] = _Day(messages, senders);
      }
    }
    final days = keys.map((k) => byKey[k] ?? const _Day(0, {})).toList();

    // أسماء نشطي اليوم فقط، لعرضها في القائمة
    final todaySenders = days.last.senders;
    final names = <String, String>{};
    for (final uid in todaySenders) {
      final v = (await db.ref('users/$uid/name').get()).value;
      names[uid] = v is String && v.trim().isNotEmpty ? v.trim() : 'مستخدم';
    }

    return _StatsData(
      total: totalValue is int ? totalValue : 0,
      keys: keys,
      days: days,
      names: names,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إحصائيات الجروب')),
      body: FutureBuilder<_StatsData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(child: Text('تعذر تحميل الإحصائيات'));
          }
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(_StatsData d) {
    final scheme = Theme.of(context).colorScheme;
    final messagesWindow = d.days.fold<int>(0, (s, x) => s + x.messages);
    final today = d.days.last;
    final activeSum = d.days.fold<int>(0, (s, x) => s + x.senders.length);
    final avgActive = activeSum / _windowDays;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _StatCard(
              icon: Icons.forum_rounded,
              label: 'إجمالي الرسائل',
              value: '${d.total}',
            ),
            _StatCard(
              icon: Icons.date_range_rounded,
              label: 'آخر $_windowDays يوماً',
              value: '$messagesWindow',
            ),
            _StatCard(
              icon: Icons.people_alt_rounded,
              label: 'نشطون اليوم',
              value: '${today.senders.length}',
            ),
            _StatCard(
              icon: Icons.trending_up_rounded,
              label: 'متوسط النشطين يومياً',
              value: avgActive.toStringAsFixed(1),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _Section(
          title: 'الرسائل يومياً',
          child: _BarChart(
            values: [for (final x in d.days) x.messages],
            keys: d.keys,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: 16),
        _Section(
          title: 'الأعضاء النشطون يومياً',
          child: _BarChart(
            values: [for (final x in d.days) x.senders.length],
            keys: d.keys,
            color: scheme.tertiary,
          ),
        ),
        const SizedBox(height: 16),
        _Section(
          title: 'نشطو اليوم',
          child: today.senders.isEmpty
              ? const Text('لا يوجد نشاط اليوم بعد')
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final uid in today.senders)
                      Chip(label: Text(d.names[uid] ?? 'مستخدم')),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        const Text(
          'الأعضاء النشطون هم من أرسلوا رسالة في ذلك اليوم. الإحصائيات تبدأ من وقت تفعيل التتبع، ولا تشمل الرسائل السابقة أو المحذوفة.',
          style: TextStyle(fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 160,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: scheme.primary),
          const SizedBox(height: 10),
          Text(value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// مخطط أعمدة بسيط بلا مكتبات خارجية
class _BarChart extends StatelessWidget {
  const _BarChart({required this.values, required this.keys, required this.color});

  final List<int> values;
  final List<String> keys;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final maxV = values.fold<int>(1, (m, v) => v > m ? v : m);
    return SizedBox(
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('${values[i]}',
                        style: const TextStyle(fontSize: 9)),
                    const SizedBox(height: 2),
                    Container(
                      height: 96 * (values[i] / maxV),
                      decoration: BoxDecoration(
                        color: values[i] == 0
                            ? color.withValues(alpha: 0.12)
                            : color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      keys[i].substring(8),
                      style: const TextStyle(fontSize: 9),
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
