import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

// تسجيل الدخول بحساب Google. يعيد null إذا ألغى المستخدم الاختيار
Future<UserCredential?> signInWithGoogle() async {
  final google = GoogleSignIn(scopes: ['email']);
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
  return FirebaseAuth.instance.signInWithCredential(credential);
}

// الحساب يُعتبر موثّقاً إذا كان بريده مؤكداً أو دخل برقم الهاتف أو Google
bool isAccountVerified(User user) {
  if (user.emailVerified) return true;
  return user.providerData.any(
    (p) => p.providerId == 'phone' || p.providerId == 'google.com',
  );
}
