import 'package:firebase_database/firebase_database.dart';

// الحد الأدنى لطول اسم المستخدم
const int kMinUsernameLength = 3;

// يقبل الأحرف الإنجليزية الصغيرة والأرقام والشرطة السفلية فقط
final RegExp _usernamePattern = RegExp(r'^[a-z0-9_]+$');

// يعيد رسالة الخطأ، أو null إذا كان الاسم صالحاً
String? validateUsername(String raw) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return 'أدخل اسم المستخدم';
  if (value.length < kMinUsernameLength) {
    return 'اسم المستخدم يجب أن يكون $kMinUsernameLength أحرف على الأقل';
  }
  if (!_usernamePattern.hasMatch(value)) {
    return 'يسمح فقط بالأحرف الإنجليزية والأرقام و _';
  }
  return null;
}

// يحجز الاسم للمستخدم بشكل ذري. يعيد false إذا كان الاسم مستخدماً
Future<bool> claimUsername(String uid, String raw) async {
  final username = raw.trim().toLowerCase();
  final ref = FirebaseDatabase.instance.ref('usernames/$username');

  final result = await ref.runTransaction((current) {
    // لو كان الاسم محجوزاً لي أنا أصلاً (محاولة سابقة انقطعت) نعتبره حجزاً ناجحاً
    if (current == uid) return Transaction.success(uid);
    if (current != null) return Transaction.abort();
    return Transaction.success(uid);
  });

  return result.committed;
}

// يتحقق مما إذا كان الاسم متاحاً قبل الحجز (للعرض الفوري فقط)
Future<bool> isUsernameAvailable(String raw) async {
  final username = raw.trim().toLowerCase();
  final snap = await FirebaseDatabase.instance.ref('usernames/$username').get();
  return !snap.exists;
}
