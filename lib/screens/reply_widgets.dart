import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'stickers.dart';
import 'text_format.dart';

/// يسحب الرسالة أفقياً إلى الداخل للرد عليها:
/// رسائلي (يمين) تُسحب لليسار، ورسائل الآخرين (يسار) تُسحب لليمين.
class SwipeToReply extends StatefulWidget {
  final bool isMe;
  final VoidCallback onReply;
  final Widget child;
  /// false = لا يمكن السحب للرد (مثل الملصقات)
  final bool enabled;

  const SwipeToReply({
    super.key,
    required this.isMe,
    required this.onReply,
    required this.child,
    this.enabled = true,
  });

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  // أقصى مسافة للسحب، ومسافة تفعيل الرد
  static const double _maxDrag = 72;
  static const double _trigger = 56;

  double _dx = 0;

  // +1 للسحب نحو اليمين، -1 للسحب نحو اليسار (الداخل)
  double get _inward => widget.isMe ? 1 : -1;

  void _onUpdate(DragUpdateDetails d) {
    if (!widget.enabled) return;
    var next = _dx + d.delta.dx;
    // نسمح بالحركة نحو الداخل فقط
    if (next * _inward < 0) next = 0;
    if (next.abs() > _maxDrag) next = _maxDrag * _inward;
    setState(() => _dx = next);
  }

  void _onEnd(DragEndDetails _) {
    if (_dx.abs() >= _trigger) {
      // اهتزاز خفيف عند تفعيل الرد
      HapticFeedback.mediumImpact();
      widget.onReply();
    }
    setState(() => _dx = 0);
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_dx.abs() / _trigger).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: _onEnd,
      onHorizontalDragCancel: () => setState(() => _dx = 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // أيقونة الرد تظهر في الفراغ الذي تتركه الفقاعة عند السحب
          Positioned(
            top: 0,
            bottom: 0,
            left: widget.isMe ? -32 : null,
            right: widget.isMe ? null : -32,
            width: 24,
            child: Center(
              child: Opacity(
                opacity: progress,
                child: Icon(Icons.reply,
                    size: 20, color: Theme.of(context).colorScheme.primary),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(_dx, 0),
            // اتجاه الكتابة داخل الرسالة من اليسار إلى اليمين (الشاشات تبقى RTL)
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

/// اقتباس الرسالة التي يُرد عليها (داخل الفقاعة أو فوق حقل الكتابة)
class ReplyQuote extends StatelessWidget {
  /// الرسالة الأصلية، أو null إذا حُذفت أو انتهت صلاحيتها
  final Map<String, dynamic>? target;

  /// اسم مرسل الرسالة الأصلية (اختياري)
  final String Function(String sender)? nameOf;

  /// عند الضغط على الاقتباس: الانتقال إلى الرسالة الأصلية
  final VoidCallback? onTap;

  const ReplyQuote({super.key, required this.target, this.nameOf, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = target;
    // الاقتباس بلا رموز تنسيق، والرسالة المخفية لا يظهر محتواها فيه
    final raw = '${t?['text'] ?? ''}';
    final text = t == null
        ? 'رسالة محذوفة أو منتهية'
        : (hasSpoiler(raw) ? 'رسالة مخفية' : messagePreviewText(raw));
    const accent = Color(0xFF3F7FD0);
    final name =
        (t != null && nameOf != null) ? nameOf!('${t['sender'] ?? ''}') : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: t == null ? null : onTap,
      child: Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        border: const Border(right: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (name != null)
            Text(
              name,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
          Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
      ),
    );
  }
}
