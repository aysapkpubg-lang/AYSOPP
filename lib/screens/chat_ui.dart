import 'package:flutter/material.dart';

/// يعرض فاصل التاريخ فوق أول رسالة في كل يوم.
class DayHeader extends StatelessWidget {
  final Object? timeMs;
  final Object? previousMs;
  final int nowMs;
  final Widget child;

  const DayHeader({
    super.key,
    required this.timeMs,
    required this.previousMs,
    required this.nowMs,
    required this.child,
  });

  static DateTime? _day(Object? ms) {
    if (ms is! int) return null;
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return DateTime(d.year, d.month, d.day);
  }

  String _label(DateTime day) {
    final now = DateTime.fromMillisecondsSinceEpoch(nowMs);
    if (day == DateTime(now.year, now.month, now.day)) return 'اليوم';
    if (day == DateTime(now.year, now.month, now.day - 1)) return 'أمس';
    return '${day.day}/${day.month}/${day.year}';
  }

  @override
  Widget build(BuildContext context) {
    final day = _day(timeMs);
    final show = day != null && day != _day(previousMs);
    // البنية ثابتة حتى لا تُفقد حالة الرسالة عند ظهور الفاصل أو اختفائه
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (show)
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xCC132544),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x1FFFFFFF)),
              ),
              child: Text(
                _label(day),
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          )
        else
          const SizedBox.shrink(),
        child,
      ],
    );
  }
}

/// منطقة الرسائل: تُعرض فوق خلفية الدردشة مباشرة (مثل الجروب) بدون لوحة فاتحة.
class MessagesPanel extends StatelessWidget {
  final Widget child;

  const MessagesPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

/// زر الإرسال: يكبر ويضيء عند وجود نص.
class SendButton extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onPressed;

  const SendButton({
    super.key,
    required this.controller,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final ready = value.text.trim().isNotEmpty;
        const duration = Duration(milliseconds: 180);
        return AnimatedScale(
          scale: ready ? 1 : 0.9,
          duration: duration,
          curve: Curves.easeOutBack,
          child: AnimatedOpacity(
            opacity: ready ? 1 : 0.6,
            duration: duration,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF3D8BFF), Color(0xFF6C4DFF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: IconButton(
                tooltip: 'إرسال',
                color: Colors.white,
                padding: const EdgeInsets.all(13),
                icon: const Icon(Icons.send_rounded),
                onPressed: onPressed,
              ),
            ),
          ),
        );
      },
    );
  }
}
