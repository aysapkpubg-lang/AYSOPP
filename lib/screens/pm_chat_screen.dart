import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'pm_chat.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

// ===================== شاشة محادثة CHAT PM =====================

const List<String> _kQuickReplies = [
  'لنلعب معاً!',
  'مرحباً بك!',
  'هل يمكنني الانضمام؟',
  'هل يوجد مكان لي؟',
];

class PmChatScreen extends StatefulWidget {
  final String otherUid;
  const PmChatScreen({super.key, required this.otherUid});

  @override
  State<PmChatScreen> createState() => _PmChatScreenState();
}

class _PmChatScreenState extends State<PmChatScreen> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    if (preset == null) _input.clear();
    try {
      await pmSendMessage(widget.otherUid, text);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إرسال الرسالة')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = pmMyUid();
    final id = pmChatId(me, widget.otherUid);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kPmBg,
        appBar: AppBar(
          backgroundColor: kPmPanel,
          foregroundColor: Colors.white,
          scrolledUnderElevation: 0,
          title: UserLive(
            uid: widget.otherUid,
            builder: (context, u) => Row(
              children: [
                UserAvatar(user: u, radius: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: NameWithBadge(
                    name: u.shownName,
                    verified: u.verified, goldVerified: u.goldVerified,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: StreamBuilder<DatabaseEvent>(
                stream: FirebaseDatabase.instance
                    .ref('pm_messages/$id')
                    .orderByChild('time')
                    .limitToLast(200)
                    .onValue,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const Center(
                      child: Text('تعذر تحميل الرسائل',
                          style: TextStyle(color: Colors.white70)),
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final v = snap.data!.snapshot.value;
                  final msgs = <Map<dynamic, dynamic>>[];
                  if (v is Map) {
                    v.forEach((_, val) {
                      if (val is Map) msgs.add(val);
                    });
                  }
                  int timeOf(Map m) => m['time'] is int ? m['time'] as int : 0;
                  msgs.sort((a, b) => timeOf(a).compareTo(timeOf(b)));
                  final shown = msgs.reversed.toList();

                  if (shown.isEmpty) {
                    return const Center(
                      child: Text('ابدأ المحادثة الآن',
                          style: TextStyle(color: Colors.white54)),
                    );
                  }
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final m = shown[i];
                      return _PmBubble(
                        mine: '${m['from']}' == me,
                        text: '${m['text'] ?? ''}',
                      );
                    },
                  );
                },
              ),
            ),
            // الرسائل السريعة فوق حقل الكتابة
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _kQuickReplies.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => _send(_kQuickReplies[i]),
                  child: PmChamferBox(
                    cut: 8,
                    color: kPmSteel,
                    border: kPmGold.withOpacity(0.6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    child: Text(
                      _kQuickReplies[i],
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // شريط الإدخال
            Container(
              color: kPmPanel,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 128,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: 'إدخال رسالة',
                        hintStyle: TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: kPmSteel,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _send,
                    child: const PmChamferBox(
                      cut: 8,
                      color: kPmGold,
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.send_rounded, color: Colors.black),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PmBubble extends StatelessWidget {
  final bool mine;
  final String text;
  const _PmBubble({required this.mine, required this.text});

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.72;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: PmChamferBox(
          cut: 9,
          color: mine ? kPmGold.withOpacity(0.18) : kPmSteel,
          border: mine ? kPmGold : Colors.white24,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            text,
            style: const TextStyle(color: Colors.white, height: 1.5),
          ),
        ),
      ),
    );
  }
}
