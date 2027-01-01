import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

// ===================== وضع CHAT PM: البيانات والتصميم =====================
// هذا الوضع له نظام محادثات مستقل تماماً عن CHAT:
//   pm_user_chats/<uid>/<chatId>  قائمة محادثات كل مستخدم
//   pm_messages/<chatId>/<msgId>  الرسائل
// معرّف المحادثة = المعرّفان مرتبان أبجدياً ومفصولان بـ _

const Color kPmGold = Color(0xFFF2A900);
const Color kPmPanel = Color(0xFF1B1F14);
const Color kPmSteel = Color(0xFF262B30);
const Color kPmBg = Color(0xFF15181C);

String pmMyUid() => currentUserId()!;

String pmChatId(String a, String b) =>
    a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

DatabaseReference pmUserChatsRef(String uid) =>
    FirebaseDatabase.instance.ref('pm_user_chats/$uid');

/// يكتب الرسالة ويحدّث قائمة المحادثة عند الطرفين دفعة واحدة
Future<void> pmSendMessage(String otherUid, String text) async {
  final me = pmMyUid();
  final id = pmChatId(me, otherUid);
  final key = FirebaseDatabase.instance.ref('pm_messages/$id').push().key!;
  final now = ServerValue.timestamp;
  await FirebaseDatabase.instance.ref().update({
    'pm_messages/$id/$key': {'from': me, 'text': text, 'time': now},
    'pm_user_chats/$me/$id': {'with': otherUid, 'updatedAt': now},
    'pm_user_chats/$otherUid/$id': {'with': me, 'updatedAt': now},
  });
}

/// مسار مستطيل بزوايا مقطوعة
class ChamferClipper extends CustomClipper<Path> {
  final double cut;
  const ChamferClipper(this.cut);

  @override
  Path getClip(Size size) {
    final c = cut.clamp(0.0, size.shortestSide / 2);
    return Path()
      ..moveTo(c, 0)
      ..lineTo(size.width - c, 0)
      ..lineTo(size.width, c)
      ..lineTo(size.width, size.height - c)
      ..lineTo(size.width - c, size.height)
      ..lineTo(c, size.height)
      ..lineTo(0, size.height - c)
      ..lineTo(0, c)
      ..close();
  }

  @override
  bool shouldReclip(covariant ChamferClipper old) => old.cut != cut;
}

/// خط إطار يتبع الزوايا المقطوعة
class _ChamferBorderPainter extends CustomPainter {
  final double cut;
  final Color color;
  const _ChamferBorderPainter(this.cut, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = ChamferClipper(cut).getClip(size);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _ChamferBorderPainter old) =>
      old.cut != cut || old.color != color;
}

/// صندوق بزوايا مقطوعة، مع إطار اختياري
class PmChamferBox extends StatelessWidget {
  final Widget child;
  final double cut;
  final Color color;
  final Color? border;
  final EdgeInsetsGeometry? padding;
  const PmChamferBox({
    super.key,
    required this.child,
    this.cut = 10,
    this.color = kPmPanel,
    this.border,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter:
          border == null ? null : _ChamferBorderPainter(cut, border!),
      child: ClipPath(
        clipper: ChamferClipper(cut),
        child: Container(
          color: color,
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}
