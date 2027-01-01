import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../chat_api/current_user.dart';
import '../chat_api/server_auth.dart' show chatApiBase;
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

/// ترويسات الطلب: توكن Firebase الحالي
Future<Map<String, String>> pmAuthHeaders() async {
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  if (token == null) throw Exception('not signed in');
  return {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };
}

/// يرسل الرسالة عبر الخادم (يكتبها في PostgreSQL)
Future<void> pmSendMessage(String otherUid, String text) async {
  final res = await http.post(
    Uri.parse('$chatApiBase/api/pm/$otherUid/messages'),
    headers: await pmAuthHeaders(),
    body: jsonEncode({'text': text}),
  );
  if (res.statusCode != 201) {
    throw Exception('send failed ${res.statusCode}');
  }
}

/// يجلب آخر رسائل المحادثة من الخادم
Future<List<Map<String, dynamic>>> pmFetchMessages(String otherUid) async {
  final res = await http.get(
    Uri.parse('$chatApiBase/api/pm/$otherUid/messages'),
    headers: await pmAuthHeaders(),
  );
  if (res.statusCode != 200) {
    throw Exception('load failed ${res.statusCode}');
  }
  return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
}

/// يجلب قائمة محادثات المستخدم من الخادم
Future<List<Map<String, dynamic>>> pmFetchChats() async {
  final res = await http.get(
    Uri.parse('$chatApiBase/api/pm/chats'),
    headers: await pmAuthHeaders(),
  );
  if (res.statusCode != 200) {
    throw Exception('load chats failed ${res.statusCode}');
  }
  return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
}

/// جلب دوري: يعيد الجلب كل ثلاث ثوانٍ، ويُظهر الخطأ فقط إذا فشل الجلب الأول
Stream<T> pmPoll<T>(Future<T> Function() fetch,
    {Duration every = const Duration(seconds: 3)}) async* {
  var first = true;
  while (true) {
    try {
      yield await fetch();
      first = false;
    } catch (_) {
      if (first) rethrow;
    }
    await Future.delayed(every);
  }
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
