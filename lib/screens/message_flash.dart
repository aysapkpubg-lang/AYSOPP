import 'dart:math' as math;

import 'package:flutter/material.dart';

/// وميض لطيف يبرز الرسالة بعد الانتقال إليها من اقتباس الرد.
/// [target] يعني أن هذه الرسالة هي المقصودة، و[trigger] يتغيّر مع كل انتقال
/// فيُعاد الوميض حتى لو كانت الرسالة نفسها مُبرزة من قبل.
class FlashHighlight extends StatefulWidget {
  final bool target;
  final int trigger;
  final Widget child;

  const FlashHighlight({
    super.key,
    required this.target,
    required this.trigger,
    required this.child,
  });

  @override
  State<FlashHighlight> createState() => _FlashHighlightState();
}

class _FlashHighlightState extends State<FlashHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    // عنصر يُبنى للمرة الأولى وهو المقصود (بعد التمرير إليه)
    if (widget.target && widget.trigger > 0) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant FlashHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target && widget.trigger != oldWidget.trigger) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        // نبضة واحدة ناعمة: تصاعد ثم تلاشٍ
        final pulse = math.sin(math.pi * _controller.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: color.withValues(alpha: 0.22 * pulse.clamp(0.0, 1.0)),
          ),
          child: child,
        );
      },
    );
  }
}
