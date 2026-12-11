import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// البلاغات والملاحظات: المستخدم يكتب فقط، والقراءة للأدمن (تفرضها قواعد قاعدة البيانات)
const int kReportNoteMax = 500;
const int kFeedbackMax = 1000;

/// الإبلاغ عن رسالة في محادثة خاصة (isGroup = false) أو في جروب
Future<void> reportMessage(
  BuildContext context, {
  required Map<String, dynamic> message,
  required String chatId,
  required bool isGroup,
}) {
  return _askAndSend(context, 'الإبلاغ عن رسالة', {
    'type': 'message',
    'chatType': isGroup ? 'group' : 'private',
    'chatId': chatId,
    'messageId': message['id'],
    'reportedUid': message['sender'],
    // نسخة من النص لأن الرسالة تُحذف تلقائياً بعد 71 ساعة
    'messageText': '${message['text'] ?? ''}',
  });
}

/// الإبلاغ عن مستخدم من صفحته
Future<void> reportUser(BuildContext context, String uid) {
  return _askAndSend(context, 'الإبلاغ عن مستخدم', {
    'type': 'user',
    'reportedUid': uid,
  });
}

Future<void> _askAndSend(
    BuildContext context, String title, Map<String, dynamic> data) async {
  final messenger = ScaffoldMessenger.of(context);
  final note = await showDialog<String>(
    context: context,
    builder: (_) => _ReportDialog(title: title),
  );
  if (note == null) return;
  try {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final reportRef = FirebaseDatabase.instance.ref('reports').push();
    // معرّف الإشعار يُحفظ في البلاغ، ليحدّث الأدمن هذا الإشعار نفسه لاحقاً
    final notifRef = FirebaseDatabase.instance.ref('user_notifications/$uid').push();
    await reportRef.set({
      ...data,
      'reporterUid': uid,
      'note': note,
      'time': ServerValue.timestamp,
      'notifId': notifRef.key ?? '',
    });
    messenger.showSnackBar(const SnackBar(content: Text('تم إرسال البلاغ')));
    final reportId = reportRef.key ?? '';
    if (reportId.isNotEmpty) {
      try {
        await _notifyReportReceived(data, reportId, notifRef);
      } catch (_) {
        // البلاغ أُرسل بنجاح، والإشعار تفصيل إضافي
      }
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('تعذر إرسال البلاغ: $e')));
  }
}

/// إشعار للمبلِّغ بأن بلاغه قيد المراجعة، يُكتب في صندوق إشعاراته ومرتبط بالبلاغ
Future<void> _notifyReportReceived(
    Map<String, dynamic> data, String reportId, DatabaseReference notifRef) async {
  final db = FirebaseDatabase.instance;
  var name = 'المستخدم';
  try {
    final raw = (await db.ref('users/${data['reportedUid']}/name').get()).value;
    if (raw is String && raw.trim().isNotEmpty) name = raw.trim();
  } catch (_) {}

  final msg = '${data['messageText'] ?? ''}';
  final snippet = msg.length > 120 ? '${msg.substring(0, 120)}…' : msg;
  final isMessage = data['type'] == 'message';
  final text = isMessage && snippet.isNotEmpty
      ? 'تم استلام بلاغك ضد $name وهو الآن قيد المراجعة.\nالرسالة: $snippet'
      : 'تم استلام بلاغك ضد $name وهو الآن قيد المراجعة.';

  await notifRef.set({
    'type': 'info',
    'title': 'البلاغ قيد المراجعة',
    'text': text,
    'time': ServerValue.timestamp,
    'reportId': reportId,
  });
}

class _ReportDialog extends StatefulWidget {
  final String title;

  const _ReportDialog({required this.title});

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _note,
          maxLength: kReportNoteMax,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'اكتب ملاحظة توضيحية (اختياري)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _note.text.trim()),
            child: const Text('إرسال البلاغ'),
          ),
        ],
      ),
    );
  }
}

/// إشعار للمرسل بأن ملاحظته قيد المراجعة
Future<void> _notifyFeedbackReceived(
    String text, String feedbackId, DatabaseReference notifRef) async {
  final snippet = text.length > 120 ? '${text.substring(0, 120)}…' : text;
  await notifRef.set({
    'type': 'info',
    'title': 'الملاحظة قيد المراجعة',
    'text': 'شكراً لملاحظتك، وصلت إلى فريق المراجعة وهي الآن قيد المراجعة.\nالملاحظة: $snippet',
    'time': ServerValue.timestamp,
    'feedbackId': feedbackId,
  });
}

/// صفحة إرسال ملاحظة إلى الأدمن
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final fbRef = FirebaseDatabase.instance.ref('feedback').push();
      // معرّف الإشعار يُحفظ مع الملاحظة ليحدّثه الأدمن لاحقاً
      final notifRef = FirebaseDatabase.instance.ref('user_notifications/$uid').push();
      await fbRef.set({
        'uid': uid,
        'text': text,
        'time': ServerValue.timestamp,
        'notifId': notifRef.key ?? '',
      });
      messenger.showSnackBar(const SnackBar(content: Text('تم إرسال ملاحظتك')));
      final feedbackId = fbRef.key ?? '';
      if (feedbackId.isNotEmpty) {
        try {
          await _notifyFeedbackReceived(text, feedbackId, notifRef);
        } catch (_) {
          // الملاحظة أُرسلت بنجاح، والإشعار تفصيل إضافي
        }
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر الإرسال: $e')));
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إرسال ملاحظة')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                maxLength: kFeedbackMax,
                minLines: 6,
                maxLines: 12,
                decoration: const InputDecoration(
                  hintText: 'اكتب ملاحظتك للأدمن...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sending ? null : _send,
                icon: const Icon(Icons.send),
                label: Text(_sending ? 'جارٍ الإرسال...' : 'إرسال'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
