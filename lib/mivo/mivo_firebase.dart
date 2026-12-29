import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// إعدادات مشروع ميفو (aysopp-fc492) المنفصل عن مشروع الدردشات.
/// القيم مأخوذة من google-services.json الخاص بمشروع ميفو، وإعداد الويب من تطبيق الويب في Firebase.
class MivoFirebaseOptions {
  /// إعداد أندرويد: لم يتغير.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBKdrrLCacaKKMaMkY8QAxApZRTjUJTdi8',
    appId: '1:999472017372:android:71a6b68b2b7d27e4226919',
    messagingSenderId: '999472017372',
    projectId: 'aysopp-fc492',
    databaseURL:
        'https://aysopp-fc492-default-rtdb.europe-west1.firebasedatabase.app',
  );

  /// إعداد الويب.
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAs_gTcq78E-XLMa5nb8d-5q_FOsaMbVs0',
    authDomain: 'aysopp-fc492.firebaseapp.com',
    appId: '1:999472017372:web:24c10501a00445dc226919',
    messagingSenderId: '999472017372',
    projectId: 'aysopp-fc492',
    storageBucket: 'aysopp-fc492.firebasestorage.app',
    measurementId: 'G-21JRWDXGCG',
    databaseURL:
        'https://aysopp-fc492-default-rtdb.europe-west1.firebasedatabase.app',
  );

  /// يختار الإعداد حسب المنصة: الويب يستخدم إعداد الويب، والباقي يستخدم أندرويد كما كان.
  static FirebaseOptions get options => kIsWeb ? web : android;
}

/// تهيئة تطبيق Firebase ثانٍ باسم 'mivo' يعمل جنباً إلى جنب مع تطبيق الدردشات.
class MivoFirebase {
  static const String appName = 'mivo';
  static FirebaseApp? _app;

  static Future<FirebaseApp> init() async {
    if (_app != null) return _app!;
    try {
      _app = Firebase.app(appName);
    } catch (_) {
      _app = await Firebase.initializeApp(
        name: appName,
        options: MivoFirebaseOptions.options,
      );
    }
    return _app!;
  }

  /// المتاحة بعد init(): قاعدة بيانات ميفو ومعرّف الحساب المسجّل.
  static FirebaseDatabase? get db =>
      _app == null ? null : FirebaseDatabase.instanceFor(app: _app!);

  static String? get currentUid => _app == null
      ? null
      : FirebaseAuth.instanceFor(app: _app!).currentUser?.uid;

  static Future<FirebaseAuth> get auth async =>
      FirebaseAuth.instanceFor(app: await init());

  static Future<FirebaseDatabase> get database async =>
      FirebaseDatabase.instanceFor(app: await init());
}

/// عمليات الحساب في ميفو: الدخول، إنشاء الحساب، حفظ الملف الشخصي، واستعادة كلمة المرور.
class MivoAuth {
  /// يرجع رسالة خطأ بالعربية، أو null إذا نجحت العملية.
  static Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final auth = await MivoFirebase.auth;
      await auth.signInWithEmailAndPassword(email: email, password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e.code);
    } catch (_) {
      return 'تعذر تسجيل الدخول، حاول مرة أخرى';
    }
  }

  static Future<String?> signUp({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    try {
      final auth = await MivoFirebase.auth;
      final cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(name);
      final db = await MivoFirebase.database;
      final usernameRef = db.ref('mivo_usernames/$username');
      try {
        // حجز اسم المستخدم أولاً حتى لا يتكرر بين الحسابات
        await usernameRef.set(user.uid);
        // الملف الخاص: الطوابع الزمنية تبدأ فترة التبريد من لحظة الإنشاء
        await db.ref('mivo_users/${user.uid}').set({
          'name': name,
          'username': username,
          'email': email,
          'createdAt': ServerValue.timestamp,
          'lastNameChangeAt': ServerValue.timestamp,
          'lastUsernameChangeAt': ServerValue.timestamp,
        });
        // نسخة عامة يقرأها الجميع: الاسم واليوز فقط
        await db.ref('mivo_public_users/${user.uid}').set({
          'name': name,
          'username': username,
        });
      } catch (e) {
        // تراجع: إزالة الحجز وحذف الحساب الذي أُنشئ للتو ليعيد المستخدم المحاولة
        try {
          await usernameRef.remove();
        } catch (_) {}
        try {
          await user.delete();
        } catch (_) {}
        rethrow;
      }
      await _sendVerificationAfterSignUp(user);
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e.code);
    } catch (e) {
      return 'تعذر إنشاء الحساب: $e';
    }
  }

  /// آخر خطأ حدث عند إرسال رابط التحقق بعد التسجيل، وتعرضه شاشة التحقق.
  static String? pendingVerificationError;

  /// يرسل رابط التحقق بعد إنشاء الحساب. الفشل لا يُلغي الحساب، لكنه يُحفظ
  /// في [pendingVerificationError] ليظهر للمستخدم بدل أن يُخفى.
  static Future<void> _sendVerificationAfterSignUp(User user) async {
    try {
      await user.sendEmailVerification();
      pendingVerificationError = null;
    } on FirebaseAuthException catch (e) {
      pendingVerificationError = _message(e.code);
    } catch (e) {
      pendingVerificationError = 'تعذر إرسال الرابط: $e';
    }
  }

  /// يحدّث الحساب الحالي من الخادم ويعيده، أو null إن لم يكن هناك حساب.
  static Future<User?> refreshCurrentUser() async {
    final auth = await MivoFirebase.auth;
    final user = auth.currentUser;
    if (user == null) return null;
    try {
      await user.reload();
    } catch (_) {
      // بدون إنترنت نستخدم الحالة المخزنة
    }
    return auth.currentUser;
  }

  /// يعيد إرسال رابط التحقق. يعيد null عند النجاح، أو رسالة خطأ بالعربية.
  static Future<String?> resendVerification() async {
    try {
      final auth = await MivoFirebase.auth;
      await auth.currentUser?.sendEmailVerification();
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e.code);
    } catch (e) {
      return 'تعذر إرسال الرابط: $e';
    }
  }

  /// يعيد null عند النجاح، و'' إن ألغى المستخدم الاختيار، أو رسالة خطأ بالعربية.
  static Future<String?> signInWithGoogle() async {
    try {
      final auth = await MivoFirebase.auth;
      if (kIsWeb) {
        // على الويب: نافذة دخول جوجل من المتصفح
        await auth.signInWithPopup(GoogleAuthProvider());
      } else {
        // الدخول عبر كود Android الخاص بميفو، لأن firebase_auth 5.3.1 يوجّه
        // signInWithProvider إلى مشروع الدردشات بدل التطبيق غير الافتراضي
        await const MethodChannel('aysopp/mivo_google').invokeMethod('signIn');
      }
      // ننتظر وصول الحساب إلى طبقة Dart بعد نجاح الدخول
      final user = auth.currentUser ??
          (await auth
              .userChanges()
              .firstWhere((u) => u != null)
              .timeout(const Duration(seconds: 15)))!;

      final db = await MivoFirebase.database;
      final snap = await db.ref('mivo_users/${user.uid}').get();
      if (!snap.exists) {
        // أول دخول بجوجل: ننشئ الملف الشخصي بالاسم واليوزر المولَّد
        await _createGoogleProfile(db, user);
      }
      return null;
    } on FirebaseAuthException catch (e) {
      // إغلاق نافذة الويب من المستخدم ليس خطأ
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request') {
        return '';
      }
      return _message(e.code);
    } on PlatformException catch (e) {
      // إغلاق نافذة جوجل من المستخدم ليس خطأ، فلا تظهر رسالة
      if (e.code == 'web-context-canceled' ||
          e.code == 'web-context-cancelled') {
        return '';
      }
      // مؤقت للتشخيص: نسخ نص الخطأ الكامل إلى الحافظة
      await Clipboard.setData(ClipboardData(text: '${e.code}: ${e.message}'));
      return 'خطأ جوجل (${e.code}) — نُسخ النص الكامل إلى الحافظة';
    } catch (e) {
      return 'تعذر تسجيل الدخول بجوجل: $e';
    }
  }

  /// ينشئ الملف الشخصي لحساب جوجل: الاسم من جوجل، واليوزر من البريد مع أرقام عشوائية.
  static Future<void> _createGoogleProfile(
    FirebaseDatabase db,
    User user,
  ) async {
    final name = _cleanName(user.displayName ?? '');
    final username = await _freeUsername(db, user.email ?? '');
    final usernameRef = db.ref('mivo_usernames/$username');
    await usernameRef.set(user.uid);
    try {
      await db.ref('mivo_users/${user.uid}').set({
        'name': name,
        'username': username,
        'email': user.email ?? '',
        'createdAt': ServerValue.timestamp,
        'lastNameChangeAt': ServerValue.timestamp,
        'lastUsernameChangeAt': ServerValue.timestamp,
      });
      await db.ref('mivo_public_users/${user.uid}').set({
        'name': name,
        'username': username,
      });
    } catch (_) {
      // تراجع عن الحجز فقط، ويبقى حساب جوجل فيحاول الدخول التالي إنشاء الملف
      try {
        await usernameRef.remove();
      } catch (_) {}
      rethrow;
    }
  }

  /// الاسم يُقصّر إلى 20 حرفاً كحد أقصى كما تفرضه القواعد.
  static String _cleanName(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return 'مستخدم';
    return t.length > 20 ? t.substring(0, 20) : t;
  }

  /// يولّد يوزراً غير مستخدم من جزء البريد قبل @ مع أرقام عشوائية.
  static Future<String> _freeUsername(FirebaseDatabase db, String email) async {
    final local = email
        .split('@')
        .first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
    var base = local.length > 12 ? local.substring(0, 12) : local;
    if (base.length < 3) base = 'user';
    final rnd = Random();
    for (var i = 0; i < 8; i++) {
      final candidate = '$base${1000 + rnd.nextInt(9000)}';
      final snap = await db.ref('mivo_usernames/$candidate').get();
      if (!snap.exists) return candidate;
    }
    return 'user${DateTime.now().millisecondsSinceEpoch % 100000000}';
  }

  static Future<String?> resetPassword(String email) async {
    if (email.isEmpty) return 'اكتب بريدك الإلكتروني أولاً';
    try {
      final auth = await MivoFirebase.auth;
      await auth.sendPasswordResetEmail(email: email);
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e.code);
    }
  }

  static Future<void> signOut() async {
    final auth = await MivoFirebase.auth;
    await auth.signOut();
  }

  static String _message(String code) {
    switch (code) {
      case 'invalid-email':
        return 'البريد الإلكتروني غير صحيح';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'البريد أو كلمة المرور غير صحيحة';
      case 'email-already-in-use':
        return 'هذا البريد مستخدم بالفعل';
      case 'weak-password':
        return 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل';
      case 'network-request-failed':
        return 'لا يوجد اتصال بالإنترنت';
      case 'too-many-requests':
        return 'محاولات كثيرة، انتظر قليلاً';
      default:
        return 'حدث خطأ ($code)';
    }
  }
}
