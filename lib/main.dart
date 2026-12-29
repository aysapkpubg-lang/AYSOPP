import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'firebase_options.dart';
import 'screens/account_manager.dart';
import 'screens/app_settings.dart';
import 'screens/connection_banner.dart';
import 'screens/share_intake.dart';
import 'screens/system_gate.dart';
import 'screens/transitions.dart';
import 'widgets/update_checker.dart';

// اللون الأزرق الغامق المستخدم في التطبيق
const Color kDarkBlue = Color(0xFF071C33);
// لون الأزرار والعناصر البارزة فوق الخلفية الداكنة
const Color kAccentBlue = Color(0xFF1E5A99);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 15));
    // الحفظ المحلي لـ Realtime Database غير مدعوم على الويب، فنفعّله على الأجهزة فقط
    if (!kIsWeb) {
      // حفظ البيانات (الرسائل وغيرها) محلياً في الجهاز حتى لا تُحمَّل من جديد
      FirebaseDatabase.instance.setPersistenceEnabled(true);
      // أقصى حجم يسمح به Firebase، حتى لا تُحذف البيانات المحفوظة مبكراً
      FirebaseDatabase.instance.setPersistenceCacheSizeBytes(100 * 1024 * 1024);
    }
  } catch (e, stack) {
    String? pluginError;
    if (kIsWeb) {
      pluginError = 'فشل إعداد Firebase على الويب';
    } else {
      try {
        pluginError = await const MethodChannel('aysopp/crash')
            .invokeMethod<String>('plugins');
      } catch (err) {
        pluginError = 'قناة MainActivity لا تعمل: $err';
      }
    }
    // تشخيص مؤقت: نعرض سبب فشل الإقلاع بدل البقاء على الشاشة الزرقاء
    runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              'تعذّر تشغيل التطبيق:\n\n$pluginError\n\n$e\n\n$stack',
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      ),
    ));
    return;
  }
  // حد ذاكرة الصور المفكوكة في الرام (الافتراضي أكبر بكثير)
  PaintingBinding.instance.imageCache.maximumSizeBytes = 30 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 100;
  // تشغيل الواجهة أولاً، ثم بدء الخدمات بعد رسم أول إطار حتى لا يتقطع الإقلاع
  runApp(const MyApp());
  WidgetsBinding.instance.addPostFrameCallback((_) => _startServices());
}

void _startServices() {
  // أداة تشخيص مؤقتة: عرض تقرير آخر إغلاق إن وُجد (أندرويد فقط)
  if (!kIsWeb) _showLastCrashIfAny();
  // مراقبة حالة الاتصال لإظهار شريط الانقطاع أعلى التطبيق
  ConnectionStatus.start();
  // استقبال النصوص والروابط المشاركة من تطبيقات أخرى
  ShareIntake.start();
  // تحميل الحسابات المحفوظة (التخزين المشفّر قد يبطئ الخيط الرئيسي)
  AccountManager.start();
  // تحميل إعدادات المستخدم (ومنها الوضع الداكن) عند تسجيل الدخول أو الخروج
  FirebaseAuth.instance.authStateChanges().listen((_) => AppSettings.load());
}

// أداة تشخيص مؤقتة: تعرض تقرير الإغلاق الأخير. احذفها بعد حل المشكلة.
Future<void> _showLastCrashIfAny() async {
  const channel = MethodChannel('aysopp/crash');
  try {
    final text = await channel.invokeMethod<String>('read');
    if (text == null || text.isEmpty) return;
    await channel.invokeMethod('clear');
    // ننتظر قليلاً حتى يستقر التطبيق قبل عرض النافذة
    await Future.delayed(const Duration(seconds: 2));
    final ctx = kAppNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    showDialog(
      context: ctx,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تقرير آخر إغلاق'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  } catch (_) {
    // لا نريد أن تسبب أداة التشخيص خطأ جديداً
  }
}

/// مظهر موحّد وحديث لكل النوافذ المنبثقة: حوارات، أوراق سفلية، وقوائم منسدلة
ThemeData _withModernPopups(ThemeData base) {
  final scheme = base.colorScheme;
  return base.copyWith(
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: Colors.black38,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
      ),
      contentTextStyle: TextStyle(
        fontSize: 15,
        height: 1.5,
        color: scheme.onSurfaceVariant,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black38,
      showDragHandle: true,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      textStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
  );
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
      textTheme: ThemeData(brightness: Brightness.dark).textTheme,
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
      textTheme: ThemeData(brightness: Brightness.light).textTheme,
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
        theme: _withModernPopups(_lightTheme()),
        darkTheme: _withModernPopups(_darkTheme()),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: const UpdateChecker(child: SystemGate()),
        builder: (context, child) => ConnectionBannerOverlay(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
