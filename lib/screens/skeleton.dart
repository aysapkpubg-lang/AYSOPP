import 'package:flutter/material.dart';

/// هيكل وهمي نابض يظهر أثناء تحميل قائمة (بدل الدائرة الدوارة)
class SkeletonList extends StatefulWidget {
  final int rows;
  const SkeletonList({super.key, this.rows = 6});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).brightness == Brightness.dark
        ? Colors.white12
        : Colors.black12;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: widget.rows,
        itemBuilder: (_, __) => Opacity(
          opacity: 0.4 + 0.6 * _c.value,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                CircleAvatar(radius: 22, backgroundColor: base),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(height: 12, width: 140, color: base),
                      const SizedBox(height: 8),
                      Container(height: 10, width: 220, color: base),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
