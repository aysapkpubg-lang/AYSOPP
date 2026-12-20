import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

// الاستطلاع رسالة في الجروب، ونصها علامة تشير إلى بيانات الاستطلاع في
// group_polls/<gid>/<pollId>، وأصوات الأعضاء في group_polls/<gid>/<pollId>/votes/<uid>
const String kPollPrefix = '[[poll:';
const String kPollSuffix = ']]';

String pollMarker(String pollId) => '$kPollPrefix$pollId$kPollSuffix';

String? pollIdOf(String text) {
  if (!text.startsWith(kPollPrefix) || !text.endsWith(kPollSuffix)) return null;
  final id = text.substring(kPollPrefix.length, text.length - kPollSuffix.length);
  return id.isEmpty ? null : id;
}

class PollDraft {
  final String question;
  final List<String> options;
  final bool multi;

  const PollDraft({
    required this.question,
    required this.options,
    required this.multi,
  });
}

/// ينشئ الاستطلاع في قاعدة البيانات ويعيد علامة الرسالة التي تُرسل في الجروب
Future<String> createPoll(String gid, PollDraft draft) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final ref = FirebaseDatabase.instance.ref('group_polls/$gid').push();
  final options = <String, String>{
    for (var i = 0; i < draft.options.length; i++) 'o$i': draft.options[i],
  };
  await ref.set({
    'question': draft.question,
    'options': options,
    'multi': draft.multi,
    'by': uid,
    'time': ServerValue.timestamp,
  });
  return pollMarker(ref.key!);
}

/// تحويل آمن لقيمة من قاعدة البيانات إلى خريطة
Map<String, dynamic> _asMap(Object? v) {
  if (v is Map) {
    return v.map((k, val) => MapEntry(k.toString(), val));
  }
  return <String, dynamic>{};
}

/// بطاقة الاستطلاع: تعرض الخيارات ونسبها وتحدّثها مباشرة
class PollCard extends StatelessWidget {
  final String groupId;
  final String pollId;

  const PollCard({super.key, required this.groupId, required this.pollId});

  DatabaseReference get _pollRef =>
      FirebaseDatabase.instance.ref('group_polls/$groupId/$pollId');

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final membersRef = FirebaseDatabase.instance.ref('group_members/$groupId');

    return StreamBuilder<DatabaseEvent>(
      stream: _pollRef.onSaved,
      builder: (context, snap) {
        if (snap.hasError) {
          return _shell(context, const Text('تعذر تحميل الاستطلاع'));
        }
        if (!snap.hasData) {
          return _shell(context, const LinearProgressIndicator(minHeight: 2));
        }
        final poll = _asMap(snap.data!.snapshot.value);
        if (poll.isEmpty) {
          return _shell(context, const Text('هذا الاستطلاع غير متاح'));
        }

        final options = _asMap(poll['options']);
        final keys = options.keys.toList()..sort();
        final multi = poll['multi'] == true;

        // الأصوات: لكل مصوِّت خريطة بالخيارات التي اختارها
        final votes = _asMap(poll['votes']);
        final counts = <String, int>{for (final k in keys) k: 0};
        final myPicks = <String>{};
        for (final entry in votes.entries) {
          final picks = _asMap(entry.value);
          for (final k in picks.keys) {
            if (picks[k] == true && counts.containsKey(k)) counts[k] = counts[k]! + 1;
          }
          if (entry.key == myUid) {
            myPicks.addAll(picks.keys.where((k) => picks[k] == true));
          }
        }
        final voters = votes.values.where((v) => _asMap(v).isNotEmpty).length;

        return StreamBuilder<DatabaseEvent>(
          stream: membersRef.onSaved,
          builder: (context, memSnap) {
            final members = memSnap.data == null
                ? 0
                : _asMap(memSnap.data!.snapshot.value).length;
            final participation = members == 0
                ? null
                : (voters / members * 100).clamp(0, 100).round();

            return _shell(
              context,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${poll['question'] ?? ''}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    multi ? 'يمكن اختيار أكثر من خيار' : 'اختر خياراً واحداً',
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                  const SizedBox(height: 12),
                  for (final k in keys)
                    _OptionTile(
                      label: '${options[k]}',
                      count: counts[k] ?? 0,
                      total: voters,
                      selected: myPicks.contains(k),
                      onTap: () => _toggle(k, myUid, myPicks, multi),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.how_to_vote_rounded,
                          size: 14, color: Colors.white54),
                      const SizedBox(width: 6),
                      Text(
                        '$voters مصوّت'
                        '${participation == null ? '' : ' · مشاركة $participation%'}',
                        style: const TextStyle(fontSize: 12, color: Colors.white60),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // اختيار أو إلغاء اختيار: في الاستطلاع الفردي يحل الخيار الجديد محل القديم
  Future<void> _toggle(
      String option, String myUid, Set<String> myPicks, bool multi) async {
    if (myUid.isEmpty) return;
    final next = <String>{...myPicks};
    if (next.contains(option)) {
      next.remove(option);
    } else {
      if (!multi) next.clear();
      next.add(option);
    }
    final ref = _pollRef.child('votes/$myUid');
    try {
      if (next.isEmpty) {
        await ref.remove();
      } else {
        await ref.set({for (final k in next) k: true});
      }
    } on FirebaseException {
      // تُعرض النتيجة الحالية من الاشتراك، ولا يُضاف شيء محلياً
    }
  }

  Widget _shell(BuildContext context, Widget child) {
    return Container(
      width: double.infinity,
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
      child: child,
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String label;
  final int count;
  final int total;
  final bool selected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.label,
    required this.count,
    required this.total,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : count / total;
    final percent = (share * 100).round();
    final accent = selected ? const Color(0xFF4FC3F7) : Colors.white38;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent, width: selected ? 1.5 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // شريط النسبة يتحرك بسلاسة عند تغيّر النتائج.
              // Positioned.fill يعطيه ارتفاع الصف نفسه، فلا يطلب ارتفاعاً لا نهائياً
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: share),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: value.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: Container(
                        color: selected
                            ? const Color(0x554FC3F7)
                            : const Color(0x33FFFFFF),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$percent%  ($count)',
                      style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ورقة إنشاء الاستطلاع: السؤال، من 2 إلى 6 خيارات، ونوع التصويت
Future<PollDraft?> showCreatePollSheet(BuildContext context) {
  return showModalBottomSheet<PollDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _CreatePollSheet(),
  );
}

class _CreatePollSheet extends StatefulWidget {
  const _CreatePollSheet();

  @override
  State<_CreatePollSheet> createState() => _CreatePollSheetState();
}

class _CreatePollSheetState extends State<_CreatePollSheet> {
  static const int _maxOptions = 6;
  final _question = TextEditingController();
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool _multi = false;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _filled =>
      _options.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();

  bool get _canCreate => _question.text.trim().isNotEmpty && _filled.length >= 2;

  void _submit() {
    if (!_canCreate) return;
    Navigator.pop(
      context,
      PollDraft(
        question: _question.text.trim(),
        options: _filled,
        multi: _multi,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 16),
            const Text('استطلاع جديد',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextField(
              controller: _question,
              textDirection: TextDirection.rtl,
              maxLength: 200,
              onChanged: (_) => setState(() {}),
              decoration: _decoration('السؤال'),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _options[i],
                  textDirection: TextDirection.rtl,
                  maxLength: 100,
                  onChanged: (_) => setState(() {}),
                  decoration: _decoration('الخيار ${i + 1}'),
                ),
              ),
            if (_options.length < _maxOptions)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(
                      () => _options.add(TextEditingController())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إضافة خيار'),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('السماح بأكثر من خيار'),
              value: _multi,
              onChanged: (v) => setState(() => _multi = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _canCreate ? _submit : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('نشر الاستطلاع'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        counterText: '',
      );
}
