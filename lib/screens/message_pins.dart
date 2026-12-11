import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'message_cleanup.dart';
import 'stickers.dart';
import 'text_format.dart';
import 'group_polls.dart';

/// أقصى عدد رسائل مثبتة في الدردشة أو الجروب الواحد
const int kMaxMessagePins = 5;

const Color _pinAccent = Color(0xFF3D8BFF);
const Color _pinBg = Color(0xFF132544);

/// يحوّل بيانات التثبيت في قاعدة البيانات إلى قائمة مرتبة (الأحدث تثبيتاً أولاً).
/// يتجاهل التثبيتات التي انتهت صلاحية رسالتها (حذف تلقائي بعد 71 ساعة).
List<Map<String, dynamic>> activePins(Object? v) {
  if (v is! Map) return const [];
  final now = DateTime.now().millisecondsSinceEpoch;
  final out = <Map<String, dynamic>>[];
  v.forEach((key, val) {
    if (val is! Map) return;
    if (MessageCleanup.isExpired(val['mt'], now)) return;
    out.add({'id': key.toString(), ...Map<String, dynamic>.from(val)});
  });
  int timeOf(Map<String, dynamic> p) => p['time'] is int ? p['time'] as int : now;
  out.sort((a, b) => timeOf(b).compareTo(timeOf(a)));
  return out;
}

/// يثبّت الرسالة أو يلغي تثبيتها. يُرجع رسالة خطأ عند الفشل، أو null عند النجاح.
/// نحفظ نسخة من النص مع وقت الرسالة، فيبقى التثبيت ظاهراً دون قراءة الرسالة الأصلية.
Future<String?> setMessagePin({
  required DatabaseReference pinsRef,
  required String uid,
  required Map<String, dynamic> message,
  required bool pin,
}) async {
  final id = message['id'] as String;
  try {
    if (!pin) {
      await pinsRef.child(id).remove();
      return null;
    }
    final snap = await pinsRef.get();
    final activeCount = activePins(snap.value).where((p) => p['id'] != id).length;
    if (activeCount >= kMaxMessagePins) {
      return 'وصلت للحد الأقصى ($kMaxMessagePins) من الرسائل المثبتة. ألغِ تثبيت رسالة أولاً';
    }
    await pinsRef.child(id).set({
      'by': uid,
      'sender': '${message['sender'] ?? ''}',
      'mt': message['time'] is int ? message['time'] : DateTime.now().millisecondsSinceEpoch,
      'text': '${message['text'] ?? ''}',
      'time': ServerValue.timestamp,
    });
    return null;
  } catch (_) {
    return 'تعذّر تحديث التثبيت';
  }
}

String pinPreview(Map<String, dynamic> p) {
  final t = '${p['text'] ?? ''}';
  return pollIdOf(t) != null
      ? '📊 استطلاع'
      : messagePreviewText(t);
}

/// شريط الرسالة المثبتة أعلى المحادثة. يعرض الأحدث، ويفتح القائمة الكاملة عند الضغط.
class PinnedMessageBar extends StatelessWidget {
  final List<Map<String, dynamic>> pins;
  final VoidCallback onTap;

  const PinnedMessageBar({super.key, required this.pins, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final latest = pins.first;
    final extra = pins.length - 1;
    return Material(
      color: _pinBg,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0x33FFFFFF))),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Container(width: 3, height: 34, color: _pinAccent),
              const SizedBox(width: 10),
              const Icon(Icons.push_pin_rounded, size: 18, color: _pinAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      extra > 0 ? 'رسائل مثبتة (${pins.length})' : 'رسالة مثبتة',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _pinAccent),
                    ),
                    Text(
                      pinPreview(latest),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// قائمة كل الرسائل المثبتة مع زر إلغاء التثبيت لمن يملك الصلاحية.
Future<void> showPinnedSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> pins,
  required bool Function(Map<String, dynamic> pin) canUnpin,
  required Future<void> Function(Map<String, dynamic> pin) onUnpin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0C1B36),
    builder: (ctx) {
      final list = List<Map<String, dynamic>>.from(pins);
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'الرسائل المثبتة (${list.length})',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: list.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0x22FFFFFF)),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return ListTile(
                        leading: const Icon(Icons.push_pin_rounded, color: _pinAccent),
                        title: Text(
                          pinPreview(p),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(color: Colors.white),
                        ),
                        trailing: canUnpin(p)
                            ? IconButton(
                                tooltip: 'إلغاء التثبيت',
                                icon: const Icon(Icons.close, color: Colors.white70),
                                onPressed: () async {
                                  await onUnpin(p);
                                  if (!ctx.mounted) return;
                                  if (list.length <= 1) {
                                    Navigator.pop(ctx);
                                    return;
                                  }
                                  setSheet(() => list.remove(p));
                                },
                              )
                            : null,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    },
  );
}
