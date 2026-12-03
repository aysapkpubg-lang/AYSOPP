import 'dart:math' as math;

import 'package:flutter/material.dart';

/// ثلاث نقاط تقفز بالتتابع (أنيميشن الكتابة)
class TypingDots extends StatefulWidget {
  final Color? color;
  final double size;

  const TypingDots({super.key, this.color, this.size = 5});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? DefaultTextStyle.of(context).style.color;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            // لكل نقطة تأخير بسيط عن التي قبلها
            final t = (_controller.value - i * 0.16) % 1.0;
            final bounce = t < 0.5 ? math.sin(math.pi * t * 2) : 0.0;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.size * 0.28),
              child: Transform.translate(
                offset: Offset(0, -widget.size * 0.9 * bounce),
                child: Opacity(
                  opacity: 0.45 + 0.55 * bounce,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// فقاعة كتابة تظهر وتختفي بسلاسة أسفل الرسائل
class TypingBubble extends StatelessWidget {
  final bool visible;
  final Widget? leading;

  const TypingBubble({super.key, required this.visible, this.leading});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.bottomLeft,
      child: !visible
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: TypingDots(color: scheme.onSurfaceVariant, size: 8),
                  ),
                ],
              ),
            ),
    );
  }
}

/// نص مثل «أحمد يكتب» وبجانبه نقاط متحركة
class TypingLabel extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const TypingLabel({super.key, required this.text, this.style});

  @override
  Widget build(BuildContext context) {
    final effective = style ?? const TextStyle(fontSize: 12);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(text, style: effective, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TypingDots(color: effective.color, size: 4),
        ),
      ],
    );
  }
}
