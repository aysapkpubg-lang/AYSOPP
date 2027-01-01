import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';

// نظام طلبات المراسلة: أُلغي. أي شخص يستطيع مراسلة أي شخص مباشرةً.
// الدوال باقية بتوقيعاتها حتى لا تتأثر الشاشات التي تستدعيها،
// لكنها لم تعد تفرض أي قيد أو تنشئ طلبات جديدة.
// طلبات قديمة ما زالت في قاعدة البيانات لن تُعرض إلا إن وُجدت من قبل.

String get _me => currentUserId()!;

/// كان الحد الأقصى لعدد الرسائل أثناء انتظار القبول (لم يعد مستخدماً)
const int kMaxRequestMessages = 1;

/// لا يحتاج أي إرسال إلى طلب مراسلة
Future<bool> needsMessageRequest(String recipientUid, String chatId) async {
  return false;
}

/// لا يوجد أي سبب للمنع
Future<String?> requestSendBlockReason(String recipientUid, String chatId) async {
  return null;
}

/// لا يُسجَّل أي طلب مراسلة
Future<void> registerRequestSend(String recipientUid, String chatId) async {}

/// قائمة الطلبات الواردة المعلّقة لي فقط (طلبات قديمة إن وُجدت)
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

/// قبول طلب قديم: تصبح المراسلة طبيعية
Future<void> acceptMessageRequest(String chatId) {
  return FirebaseDatabase.instance.ref().update({
    'msg_requests/$chatId/status': 'accepted',
    'user_chats/$_me/$chatId/updatedAt': ServerValue.timestamp,
  });
}

/// رفض طلب قديم: تُحذف المحادثة من قائمتي فقط
Future<void> rejectMessageRequest(String chatId) {
  return FirebaseDatabase.instance.ref().update({
    'msg_requests/$chatId/status': 'rejected',
    'user_chats/$_me/$chatId': null,
  });
}
