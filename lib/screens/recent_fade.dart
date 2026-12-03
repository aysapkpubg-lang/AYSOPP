import 'package:flutter/material.dart';

/// تأثير ظهور ناعم للرسالة الجديدة فقط (خلال آخر 4 ثوانٍ).
/// الرسائل القديمة تظهر فوراً دون حركة، فلا تتكرر الحركة عند التمرير.
class RecentFade extends StatefulWidget {
  final int? timeMs;
  final Widget child;

  const RecentFade({super.key, required this.timeMs, required this.child});

  @override
  State<RecentFade> createState() => _RecentFadeState();
}

class _RecentFadeState extends State<RecentFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  bool get _isRecent {
    // إذا لم يكتمل الوقت من الخادم بعد (رسالة قيد الإرسال) نعتبرها جديدة
    final t = widget.timeMs;
    if (t == null) return true;
    return DateTime.now().millisecondsSinceEpoch - t < 4000;
  }

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    if (_isRecent) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(curve),
        child: widget.child,
      ),
    );
  }
}
