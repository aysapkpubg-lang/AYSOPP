import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

/// انتقالات جاهزة بين الشاشات (مكتبة animations)
///
/// الاستخدام:
///   Navigator.push(context, sharedAxisRoute(const SettingsScreen()));
///   Navigator.push(context, fadeThroughRoute(const HomeScreen()));

/// انتقال محوري مشترك: انزلاق مع تلاشٍ (أفقي افتراضياً)
Route<T> sharedAxisRoute<T>(
  Widget page, {
  SharedAxisTransitionType type = SharedAxisTransitionType.horizontal,
}) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, secondaryAnimation, child) {
      return SharedAxisTransition(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        transitionType: type,
        fillColor: Colors.transparent,
        child: child,
      );
    },
  );
}

/// انتقال تلاشٍ متدرج: مناسب للتنقل بين أقسام متساوية
Route<T> fadeThroughRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, secondaryAnimation, child) {
      return FadeThroughTransition(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        fillColor: Colors.transparent,
        child: child,
      );
    },
  );
}

/// انتقال تكبير مع تلاشٍ: مناسب للشاشات الفرعية الصغيرة
///   Navigator.push(context, fadeScaleRoute(const NewChatScreen()));
Route<T> fadeScaleRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, secondaryAnimation, child) {
      return FadeScaleTransition(animation: animation, child: child);
    },
  );
}

/// نافذة حوار بتكبير وتلاشٍ بدل الظهور المفاجئ
///   showFadeScaleDialog(context, builder: (_) => AlertDialog(...));
Future<T?> showFadeScaleDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showModal<T>(
    context: context,
    configuration: FadeScaleTransitionConfiguration(
      barrierDismissible: barrierDismissible,
    ),
    builder: builder,
  );
}

/// تبديل محتوى داخل نفس الشاشة بانتقال محوري (تبويبات، حالات تحميل...)
/// مهم: أعطِ الابن مفتاحاً (Key) مختلفاً عند كل تغيير ليحدث الانتقال.
///   MotionSwitcher(child: Text(title, key: ValueKey(title)))
class MotionSwitcher extends StatelessWidget {
  const MotionSwitcher({
    super.key,
    required this.child,
    this.type = SharedAxisTransitionType.horizontal,
    this.reverse = false,
    this.duration = const Duration(milliseconds: 300),
  });

  final Widget child;
  final SharedAxisTransitionType type;
  final bool reverse;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      duration: duration,
      reverse: reverse,
      transitionBuilder: (child, primary, secondary) {
        return SharedAxisTransition(
          animation: primary,
          secondaryAnimation: secondary,
          transitionType: type,
          fillColor: Colors.transparent,
          child: child,
        );
      },
      child: child,
    );
  }
}

/// بطاقة تتحول إلى شاشة كاملة (Container Transform)
///   MotionOpenContainer(
///     closed: (context, open) => ListTile(onTap: open, title: Text('...')),
///     open: (context, close) => const DetailsScreen(),
///   )
class MotionOpenContainer extends StatelessWidget {
  const MotionOpenContainer({
    super.key,
    required this.closed,
    required this.open,
    this.closedColor,
    this.closedShape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
  });

  final Widget Function(BuildContext context, VoidCallback open) closed;
  final Widget Function(BuildContext context, VoidCallback close) open;
  final Color? closedColor;
  final ShapeBorder closedShape;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return OpenContainer(
      closedElevation: 0,
      closedColor: closedColor ?? surface,
      openColor: surface,
      middleColor: surface,
      closedShape: closedShape,
      transitionDuration: const Duration(milliseconds: 380),
      closedBuilder: closed,
      openBuilder: open,
    );
  }
}
