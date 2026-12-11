import 'package:flutter/material.dart';

/// سطر يُسحب لإظهار زرّي الأرشفة والحذف (Flutter خالص بدون مكتبات).
/// سطر واحد فقط يبقى مفتوحاً، ويُغلق عند تمرير القائمة أو الضغط عليه.
class SwipeActionsTile extends StatefulWidget {
  const SwipeActionsTile({
    super.key,
    required this.child,
    required this.archived,
    required this.onArchive,
    required this.confirmDelete,
    required this.onDelete,
  });

  final Widget child;
  final bool archived;
  final Future<void> Function() onArchive;
  final Future<bool> Function() confirmDelete;
  final Future<void> Function() onDelete;

  @override
  State<SwipeActionsTile> createState() => _SwipeActionsTileState();
}

class _SwipeActionsTileState extends State<SwipeActionsTile>
    with TickerProviderStateMixin {
  static const double _width = 160;
  static const Duration _collapseTime = Duration(milliseconds: 220);
  static final ValueNotifier<Object?> _openTile = ValueNotifier<Object?>(null);

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final AnimationController _collapse = AnimationController(
    vsync: this,
    duration: _collapseTime,
    value: 1,
  );
  ScrollPosition? _scroll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _openTile.addListener(_onOtherOpened);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.isScrollingNotifier.removeListener(_onScroll);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.isScrollingNotifier.addListener(_onScroll);
  }

  @override
  void dispose() {
    _openTile.removeListener(_onOtherOpened);
    _scroll?.isScrollingNotifier.removeListener(_onScroll);
    _slide.dispose();
    _collapse.dispose();
    super.dispose();
  }

  void _onOtherOpened() {
    if (_openTile.value != this && _slide.value > 0) _animate(false);
  }

  void _onScroll() {
    if (_scroll?.isScrollingNotifier.value == true && _slide.value > 0) {
      _animate(false);
    }
  }

  void _animate(bool open) {
    if (open) _openTile.value = this;
    _slide.animateTo(open ? 1 : 0, curve: Curves.easeOutCubic);
  }

  // السحب نحو بداية السطر: يميناً في العربية ويساراً في الإنجليزية
  double get _direction =>
      Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  void _onDragEnd(DragEndDetails d) {
    final speed = (d.primaryVelocity ?? 0) * _direction;
    if (speed > 300) {
      _animate(true);
    } else if (speed < -300) {
      _animate(false);
    } else {
      _animate(_slide.value > 0.4);
    }
  }

  // يطوي السطر ثم ينفّذ العملية، ويعيده إن بقي في مكانه (فشل مثلاً)
  Future<void> _collapseThen(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      _collapse.reverse();
      // مهلة ثابتة: تُنفَّذ العملية حتى لو أُعيد بناء السطر أثناء الحركة
      await Future<void>.delayed(_collapseTime);
      await action();
    } finally {
      _busy = false;
      if (mounted) {
        _slide.value = 0;
        _collapse.forward();
      }
    }
  }

  Future<void> _delete() async {
    _animate(false);
    if (await widget.confirmDelete()) {
      if (mounted) {
        await _collapseThen(widget.onDelete);
      } else {
        await widget.onDelete();
      }
    }
  }

  Widget _button({
    required IconData icon,
    required String label,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: Colors.white, size: 22),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Row(
          children: [
            _button(
              icon: widget.archived
                  ? Icons.unarchive_rounded
                  : Icons.archive_rounded,
              label: widget.archived ? 'استعادة' : 'أرشفة',
              colors: const [Color(0xFF4D9BE6), Color(0xFF1E5A99)],
              onTap: () => _collapseThen(widget.onArchive),
            ),
            _button(
              icon: Icons.delete_rounded,
              label: 'حذف',
              colors: const [Color(0xFFFF5A6E), Color(0xFFD32F45)],
              onTap: _delete,
            ),
          ],
        ),
      ),
    );

    return SizeTransition(
      sizeFactor: CurvedAnimation(parent: _collapse, curve: Curves.easeInOut),
      child: FadeTransition(
        opacity: _collapse,
        child: GestureDetector(
          onHorizontalDragStart: (_) => _openTile.value = this,
          onHorizontalDragUpdate: (d) =>
              _slide.value += (d.primaryDelta ?? 0) * _direction / _width,
          onHorizontalDragEnd: _onDragEnd,
          child: AnimatedBuilder(
            animation: _slide,
            child: widget.child,
            builder: (context, child) {
              final v = _slide.value;
              return ClipRect(
                child: Stack(
                  children: [
                    if (v > 0)
                      PositionedDirectional(
                        top: 0,
                        bottom: 0,
                        end: 0,
                        width: _width * v,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: AlignmentDirectional.centerStart,
                            minWidth: _width,
                            maxWidth: _width,
                            child: actions,
                          ),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(v * _width * _direction, 0),
                      // والسطر مفتوح: الضغط عليه يغلقه بدل فتح المحادثة
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: v > 0 ? () => _animate(false) : null,
                        child: AbsorbPointer(absorbing: v > 0, child: child),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
