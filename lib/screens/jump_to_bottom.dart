import 'package:flutter/material.dart';

/// زر النزول لآخر رسالة مع عدد الرسائل الجديدة.
/// يعمل مع قائمة معكوسة (reverse: true)، فآخر رسالة عند الموضع صفر.
class JumpToBottom extends StatefulWidget {
  final List<Map<String, dynamic>> messages;
  final String myUid;
  final Widget Function(ScrollController controller) builder;

  const JumpToBottom({
    super.key,
    required this.messages,
    required this.myUid,
    required this.builder,
  });

  @override
  State<JumpToBottom> createState() => _JumpToBottomState();
}

class _JumpToBottomState extends State<JumpToBottom> {
  final ScrollController _controller = ScrollController();
  bool _away = false;
  // وقت آخر رسالة لحظة صعود المستخدم للأعلى
  int _anchor = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    final away = _controller.offset > 300;
    if (away == _away) return;
    if (away) {
      _anchor = 0;
      for (final m in widget.messages) {
        final t = m['time'];
        if (t is int && t > _anchor) _anchor = t;
      }
    }
    setState(() => _away = away);
  }

  int get _newCount {
    if (!_away) return 0;
    return widget.messages.where((m) {
      final t = m['time'];
      return m['sender'] != widget.myUid && t is int && t > _anchor;
    }).length;
  }

  void _jump() {
    _controller.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = _newCount;
    return Stack(
      children: [
        Positioned.fill(child: widget.builder(_controller)),
        Positioned(
          left: 12,
          bottom: 8,
          child: IgnorePointer(
            ignoring: !_away,
            child: AnimatedScale(
              scale: _away ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Material(
                    color: const Color(0xFF132544),
                    elevation: 4,
                    shape: const CircleBorder(
                      side: BorderSide(color: Color(0x33FFFFFF)),
                    ),
                    child: IconButton(
                      tooltip: 'آخر رسالة',
                      color: Colors.white,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      onPressed: _jump,
                    ),
                  ),
                  if (count > 0)
                    Positioned(
                      top: -6,
                      right: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2F7FD1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// يضع فاصل «رسائل غير مقروءة» فوق الرسالة إذا كانت أول رسالة جديدة.
class WithUnreadDivider extends StatelessWidget {
  final bool show;
  final Widget child;

  const WithUnreadDivider({super.key, required this.show, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!show) return child;
    const line = Expanded(child: Divider(color: Color(0x33FFFFFF)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              line,
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF132544),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'رسائل غير مقروءة',
                  style: TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
              line,
            ],
          ),
        ),
        child,
      ],
    );
  }
}
