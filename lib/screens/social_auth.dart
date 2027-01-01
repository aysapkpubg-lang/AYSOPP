import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import '../chat_api/server_auth.dart';

// معرّف عميل الويب لتطبيق الدردشات (يُستخدم على الويب فقط؛ الأندرويد يقرأ إعداداته من google-services.json)
const _webGoogleClientId =
    '513442686564-nvvjis24j9nmu6o30hcskb252e592g3o.apps.googleusercontent.com';

// تسجيل الدخول بحساب Google. يعيد null إذا ألغى المستخدم الاختيار
Future<UserCredential?> signInWithGoogle() async {
  final google = GoogleSignIn(
    scopes: ['email'],
    clientId: kIsWeb ? _webGoogleClientId : null,
    serverClientId: '513442686564-nvvjis24j9nmu6o30hcskb252e592g3o.apps.googleusercontent.com',
  );
  // ننسى الحساب السابق حتى تظهر قائمة اختيار الحساب في كل مرة
  try {
    await google.signOut();
  } catch (_) {}
  final googleUser = await google.signIn();
  if (googleUser == null) return null;

  final googleAuth = await googleUser.authentication;
  final credential = GoogleAuthProvider.credential(
    accessToken: googleAuth.accessToken,
    idToken: googleAuth.idToken,
  );
  // جلسة السيرفر الجديد: لا تمنع الدخول عبر Firebase إن فشلت
  await linkServerSession(googleAuth.idToken);
  return FirebaseAuth.instance.signInWithCredential(credential);
}

// الحساب يُعتبر موثّقاً إذا كان بريده مؤكداً أو دخل برقم الهاتف أو Google
bool isAccountVerified(User user) {
  if (user.emailVerified) return true;
  return user.providerData.any(
    (p) => p.providerId == 'phone' || p.providerId == 'google.com',
  );
}
