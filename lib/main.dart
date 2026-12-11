import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'firebase_options.dart';
import 'screens/account_manager.dart';
import 'screens/app_settings.dart';
import 'screens/auth_gate.dart';
import 'screens/connection_banner.dart';
import 'screens/share_intake.dart';
import 'screens/transitions.dart';
import 'widgets/update_checker.dart';

// اللون الأزرق الغامق المستخدم في التطبيق
const Color kDarkBlue = Color(0xFF071C33);
// لون الأزرار والعناصر البارزة فوق الخلفية الداكنة
const Color kAccentBlue = Color(0xFF1E5A99);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // حفظ البيانات (الرسائل وغيرها) محلياً في الجهاز حتى لا تُحمَّل من جديد
  FirebaseDatabase.instance.setPersistenceEnabled(true);
  FirebaseDatabase.instance.setPersistenceCacheSizeBytes(20 * 1024 * 1024);
  // حد ذاكرة الصور المفكوكة في الرام (الافتراضي أكبر بكثير)
  PaintingBinding.instance.imageCache.maximumSizeBytes = 30 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 100;
  // مراقبة حالة الاتصال لإظهار شريط الانقطاع أعلى التطبيق
  ConnectionStatus.start();
  // استقبال النصوص والروابط المشاركة من تطبيقات أخرى
  ShareIntake.start();
  // تحميل الحسابات المحفوظة بعد أول إطار، لأن التخزين المشفّر قد يبطئ الخيط الرئيسي على بعض الأجهزة
  WidgetsBinding.instance.addPostFrameCallback((_) => AccountManager.start());
  // تحميل إعدادات المستخدم (ومنها الوضع الداكن) عند تسجيل الدخول أو الخروج
  FirebaseAuth.instance.authStateChanges().listen((_) => AppSettings.load());
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  ThemeData _darkTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: kAccentBlue,
      brightness: Brightness.dark,
      surface: kDarkBlue,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: kDarkBlue,
      textTheme: GoogleFonts.cairoTextTheme(
          ThemeData(brightness: Brightness.dark).textTheme),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SmoothPageTransitionsBuilder(),
          TargetPlatform.iOS: SmoothPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: kDarkBlue,
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: kAccentBlue,
        foregroundColor: Colors.white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: kAccentBlue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  ThemeData _lightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: kAccentBlue,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: GoogleFonts.cairoTextTheme(
          ThemeData(brightness: Brightness.light).textTheme),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SmoothPageTransitionsBuilder(),
          TargetPlatform.iOS: SmoothPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: kDarkBlue,
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: kAccentBlue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppSettings.darkMode,
      builder: (context, dark, _) => MaterialApp(
        navigatorKey: kAppNavigatorKey,
        debugShowCheckedModeBanner: false,
        theme: _lightTheme(),
        darkTheme: _darkTheme(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: const UpdateChecker(child: AuthGate()),
        builder: (context, child) => ConnectionBannerOverlay(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
