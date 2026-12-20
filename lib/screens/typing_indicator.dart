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
/// فقاعة كتابة حديثة تظهر على اليمين بتدرج ناعم وذيل مدوّر،
/// وتتمايل نقاطها بموجة متتابعة. تُستخدم في الدردشة الخاصة والجماعية،
/// ويمكن أن تحمل صورة من يكتب بجانبها.
class ModernTypingBubble extends StatefulWidget {
  final bool visible;
  final Widget? avatar;

  const ModernTypingBubble({super.key, required this.visible, this.avatar});

  @override
  State<ModernTypingBubble> createState() => _ModernTypingBubbleState();
}

class _ModernTypingBubbleState extends State<ModernTypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomRight,
      child: widget.visible
          ? Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, child) => Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 0.8 + 0.2 * t,
                      alignment: Alignment.bottomRight,
                      child: child,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (widget.avatar != null) ...[
                        widget.avatar!,
                        const SizedBox(width: 6),
                      ],
                      _pill(),
                    ],
                  ),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _pill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A4C7D), Color(0xFF1B3358)],
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(14),
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(4),
        ),
        border: Border.all(color: const Color(0x26FFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: AnimatedBuilder(
        animation: _wave,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_wave.value - i * 0.18) % 1.0;
            final lift = phase < 0.5 ? math.sin(math.pi * phase * 2) : 0.0;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Transform.translate(
                offset: Offset(0, -3 * lift),
                child: Transform.scale(
                  scale: 0.75 + 0.35 * lift,
                  child: Opacity(
                    opacity: 0.45 + 0.55 * lift,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Color(0xFFBFD7FF),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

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
