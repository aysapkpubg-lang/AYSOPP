import 'package:firebase_auth/firebase_auth.dart';

/// معرّف المستخدم الحالي في الدردشات، أو null إذا لم يسجّل الدخول.
/// مكان واحد لقراءة الهوية: حالياً من Firebase، ولاحقاً من السيرفر.
String? currentUserId() => FirebaseAuth.instance.currentUser?.uid;
