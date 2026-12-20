import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';

// نظام طلبات المراسلة (مفتاحه معرّف المحادثة)
// msg_requests/معرّف_المحادثة = { chatId, sender, recipient, time, sent, status }
// status:
//   pending  : بانتظار الرد (لا تُقرأ الرسائل إلا للمرسل)
//   accepted : قُبل، فتصبح المراسلة طبيعية
//   rejected : رُفض، فلا يستطيع المرسل المراسلة
// sent: عدد الرسائل التي أرسلها المرسل أثناء الانتظار (الحد المسموح 1)

String get _me => FirebaseAuth.instance.currentUser!.uid;

/// الحد الأقصى لعدد الرسائل أثناء انتظار القبول
const int kMaxRequestMessages = 1;

/// هل يحتاج هذا الإرسال إلى طلب مراسلة؟
/// لا يحتاج إن كان المستلم يتابعني، أو إن كان الطلب قد قُبل
Future<bool> needsMessageRequest(String recipientUid, String chatId) async {
  if (recipientUid == _me) return false;
  final follows = await FirebaseDatabase.instance
      .ref('following/$recipientUid/$_me')
      .get();
  if (follows.exists) return false;
  final status = await FirebaseDatabase.instance
      .ref('msg_requests/$chatId/status')
      .get();
  return status.value != 'accepted';
}

/// يرجع سبب المنع إن كان الإرسال غير مسموح، أو null إن كان مسموحاً
Future<String?> requestSendBlockReason(String recipientUid, String chatId) async {
  final snap = await FirebaseDatabase.instance.ref('msg_requests/$chatId').get();
  if (!snap.exists) return null;
  final v = snap.value;
  if (v is! Map) return null;
  // القيود تخص المرسل فقط؛ المستلم لا يُقيَّد بطلب هو صاحب المبادرة فيه
  if (v['sender'] != _me) return null;
  final status = v['status'];
  if (status == 'rejected') {
    return 'لا يمكنك مراسلة هذا المستخدم، فقد رُفض طلبك';
  }
  if (status == 'accepted') return null;
  final sent = (v['sent'] as num?)?.toInt() ?? 0;
  if (sent >= kMaxRequestMessages) {
    return 'يمكنك إرسال رسالة واحدة فقط حتى يقبل الطرف الآخر طلبك';
  }
  return null;
}

/// تسجيل رسالة مرسلة ضمن طلب المراسلة (ينشئ الطلب إن لم يكن موجوداً)
Future<void> registerRequestSend(String recipientUid, String chatId) async {
  final ref = FirebaseDatabase.instance.ref('msg_requests/$chatId');
  final snap = await ref.get();
  if (snap.exists) {
    // الطلب موجود وليس لي: لا أعدّ شيئاً
    final v = snap.value;
    if (v is Map && v['sender'] != _me) return;
    await ref.child('sent').set(ServerValue.increment(1));
    return;
  }
  await ref.set({
    'chatId': chatId,
    'sender': _me,
    'recipient': recipientUid,
    'time': ServerValue.timestamp,
    'sent': 1,
    'status': 'pending',
  });
}

/// قائمة الطلبات الواردة المعلّقة لي فقط
Stream<List<Map<String, dynamic>>> watchIncomingRequests() {
  final db = FirebaseDatabase.instance;
  late final StreamController<List<Map<String, dynamic>>> c;
  StreamSubscription<DatabaseEvent>? sub;
  c = StreamController<List<Map<String, dynamic>>>(
    onListen: () {
      sub = db
          .ref('msg_requests')
          .orderByChild('recipient')
          .equalTo(_me)
          .onSaved
          .listen((e) {
        final v = e.snapshot.value;
        final list = <Map<String, dynamic>>[];
        if (v is Map) {
          v.forEach((chatId, data) {
            if (data is! Map) return;
            if (data['status'] != 'pending') return;
            final m = Map<String, dynamic>.from(data);
            m['chatId'] = '$chatId';
            m['senderUid'] = '${data['sender']}';
            list.add(m);
          });
        }
        list.sort((a, b) =>
            ((b['time'] ?? 0) as num).compareTo((a['time'] ?? 0) as num));
        if (!c.isClosed) c.add(list);
      }, onError: (Object err) {
        if (!c.isClosed) c.addError(err);
      });
    },
    onCancel: () => sub?.cancel(),
  );
  return c.stream;
}

/// قبول الطلب: تصبح المراسلة طبيعية، ويُحدَّث ترتيب المحادثة لتُعاد قراءتها
Future<void> acceptMessageRequest(String chatId) {
  return FirebaseDatabase.instance.ref().update({
    'msg_requests/$chatId/status': 'accepted',
    'user_chats/$_me/$chatId/updatedAt': ServerValue.timestamp,
  });
}

/// رفض الطلب: يبقى سجل الرفض، وتُحذف المحادثة من قائمتي فقط
Future<void> rejectMessageRequest(String chatId) {
  return FirebaseDatabase.instance.ref().update({
    'msg_requests/$chatId/status': 'rejected',
    'user_chats/$_me/$chatId': null,
  });
}
