import 'package:flutter/material.dart';

/// سطر حالة الرسالة المعلّقة: جارٍ الإرسال، أو فشل مع زر إعادة المحاولة.
/// يُستخدم تحت الرسالة في الجروبات، وتُعرض بمحاذاة الرسائل نفسها.
class OutboxStatusLine extends StatelessWidget {
  /// 'sending' أو 'failed'
  final String state;
  final bool isMe;
  final VoidCallback onRetry;

  const OutboxStatusLine({
    super.key,
    required this.state,
    required this.isMe,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final failed = state == 'failed';
    return Align(
      alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 2, left: 6, right: 6, bottom: 4),
        child: failed
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 14, color: Colors.redAccent),
                  const SizedBox(width: 3),
                  const Text('تعذر الإرسال',
                      style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onRetry,
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded,
                              size: 16, color: Colors.redAccent),
                          SizedBox(width: 2),
                          Text('إعادة المحاولة',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.redAccent,
                                  decoration: TextDecoration.underline)),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule_rounded, size: 12, color: Colors.grey),
                  SizedBox(width: 3),
                  Text('جارٍ الإرسال',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
      ),
    );
  }
}
