import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// مسار مسودات المستخدم: مفتاح كل مسودة هو معرّف الدردشة أو الجروب.
/// المسودات تُحفظ في حساب المستخدم فتظهر على كل أجهزته.
DatabaseReference draftsRefFor(String uid) =>
    FirebaseDatabase.instance.ref('drafts/$uid');

/// يحفظ مسودة المحادثة، أو يحذفها إذا أصبح النص فارغاً.
Future<void> saveDraft(String uid, String chatKey, String text) async {
  if (uid.isEmpty || chatKey.isEmpty) return;
  try {
    final ref = draftsRefFor(uid).child(chatKey);
    if (text.trim().isEmpty) {
      await ref.remove();
    } else {
      await ref.set({
        'text': text,
        'time': ServerValue.timestamp,
      });
    }
  } catch (_) {
    // نتجاهل الخطأ: المسودة مجرد تحسين ولا يجب أن تعطّل الكتابة
  }
}

/// يحوّل بيانات المسودات إلى خريطة: معرّف المحادثة ← النص
Map<String, String> draftsFrom(Object? v) {
  if (v is! Map) return {};
  final out = <String, String>{};
  v.forEach((key, val) {
    if (val is Map) {
      final t = val['text'];
      if (t is String && t.trim().isNotEmpty) out[key.toString()] = t;
    }
  });
  return out;
}

/// سطر "مسودة: ..." يظهر بجانب اسم المحادثة في القائمة
Widget draftLine(String text, {double fontSize = 12.5}) {
  return Text.rich(
    TextSpan(
      style: TextStyle(fontSize: fontSize),
      children: [
        const TextSpan(
          text: 'مسودة: ',
          style: TextStyle(
            color: Color(0xFFFF6B6B),
            fontWeight: FontWeight.w700,
          ),
        ),
        TextSpan(
          text: text.replaceAll('\n', ' '),
          style: const TextStyle(color: Color(0xFFFF6B6B)),
        ),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textDirection: TextDirection.rtl,
  );
}
