// نظام طلبات المراسلة مُلغى: أي شخص يستطيع مراسلة أي شخص مباشرةً.
// الدوال باقية بتوقيعاتها لأن شاشة المحادثة ما زالت تستدعيها، لكنها لا تفرض أي قيد.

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
