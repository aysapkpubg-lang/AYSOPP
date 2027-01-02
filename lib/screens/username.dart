import '../chat_api/users_api.dart';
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

// يتحقق أن الاسم غير مستخدم من حساب آخر. الخادم يفرض التفرّد عند الحفظ
Future<bool> claimUsername(String uid, String raw) async {
  final owner = await findUidByUsername(raw);
  return owner == null || owner == uid;
}

// يتحقق مما إذا كان الاسم متاحاً قبل الحفظ (للعرض الفوري فقط)
Future<bool> isUsernameAvailable(String raw) async {
  return (await findUidByUsername(raw)) == null;
}
