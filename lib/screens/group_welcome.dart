import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'groups.dart' show GroupInfo;

const FlutterSecureStorage _storage = FlutterSecureStorage();

/// هل للجروب رسالة ترحيب أو قواعد نعرضها؟
bool hasWelcomeContent(GroupInfo g) => g.welcome.isNotEmpty || g.rules.isNotEmpty;

/// الترحيب للمنضم حديثاً فقط: انضمام خلال يومين
bool joinedRecently(int joinedAtMs) =>
    DateTime.now().millisecondsSinceEpoch - joinedAtMs < 2 * 24 * 60 * 60 * 1000;

/// مفتاح إخفاء الترحيب لهذا الانضمام بعينه (يتجدد إن انضم العضو من جديد)
String _welcomeKey(String uid, String gid, int joinedAt) =>
    'group_welcome_dismissed_${uid}_${gid}_$joinedAt';

/// هل أخفى العضو الترحيب لهذا الانضمام؟
Future<bool> isWelcomeDismissed(String uid, String gid, int joinedAt) async {
  try {
    return await _storage.read(key: _welcomeKey(uid, gid, joinedAt)) == '1';
  } catch (_) {
    return false;
  }
}

/// يسجّل إخفاء الترحيب حتى لا يظهر مرة أخرى على هذا الجهاز
Future<void> dismissWelcome(String uid, String gid, int joinedAt) async {
  try {
    await _storage.write(key: _welcomeKey(uid, gid, joinedAt), value: '1');
  } catch (_) {}
}

/// رسالة الترحيب تظهر كرسالة عادية في أعلى المحادثة، للمنضم فقط
class GroupWelcomeBubble extends StatelessWidget {
  const GroupWelcomeBubble({
    super.key,
    required this.group,
    required this.onDismiss,
  });

  final GroupInfo group;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.8;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        decoration: const BoxDecoration(
          color: Color(0xFF1B3A5C),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'أهلاً بك في ${group.shownName}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: Colors.white),
            ),
            if (group.welcome.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(group.welcome,
                  style: const TextStyle(color: Colors.white, height: 1.5)),
            ],
            if (group.rules.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'قواعد الجروب',
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: Color(0xFF6CB8FF)),
              ),
              const SizedBox(height: 4),
              Text(group.rules,
                  style: const TextStyle(color: Colors.white, height: 1.5)),
            ],
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onDismiss,
                child: const Text('فهمت',
                    style: TextStyle(color: Color(0xFF6CB8FF))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// نافذة الترحيب والقواعد. تُستخدم عند الانضمام ومن معلومات الجروب
Future<void> showGroupWelcome(BuildContext context, GroupInfo g) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: const Color(0xFF132544),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('أهلاً بك في ${g.shownName}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (g.welcome.isNotEmpty) ...[
                Text(g.welcome, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 16),
              ],
              if (g.rules.isNotEmpty) ...[
                const Row(
                  children: [
                    Icon(Icons.rule_rounded, size: 18, color: Color(0xFF6CB8FF)),
                    SizedBox(width: 6),
                    Text(
                      'قواعد الجروب',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: Color(0xFF6CB8FF)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(g.rules, style: const TextStyle(height: 1.5)),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('فهمت'),
          ),
        ],
      ),
    ),
  );
}
