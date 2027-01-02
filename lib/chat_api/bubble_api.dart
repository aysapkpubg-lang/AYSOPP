import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// أنماط الفقاعات وحالة تأثير الإرسال لي وللطرف الآخر، من الخادم
typedef BubbleStyles = ({String? me, String? other, bool meEffect, bool otherEffect});

Future<BubbleStyles> fetchBubbleStyles(String otherUid) async {
  const empty = (me: null, other: null, meEffect: true, otherEffect: true);
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/chat/$otherUid/bubble-styles'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return empty;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      me: data['me'] as String?,
      other: data['other'] as String?,
      meEffect: data['meEffect'] != false,
      otherEffect: data['otherEffect'] != false,
    );
  } catch (_) {
    return empty;
  }
}

/// يختار نمطاً لي، أو يزيله بـ null. يرجع رمز الحالة (200 عند النجاح، 403 عند عدم الإتاحة)
Future<int> setBubbleStyleOnServer(String? style) async {
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    final res = await http.put(
      Uri.parse('$chatApiBase/api/me/bubble-style'),
      headers: headers,
      body: jsonEncode({'style': style}),
    );
    return res.statusCode;
  } catch (_) {
    return 0;
  }
}

/// يفعّل تأثير الإرسال لي أو يعطّله على الخادم
Future<void> setSendEffectOnServer(bool enabled) async {
  try {
    final headers = {...await pmAuthHeaders(), 'Content-Type': 'application/json'};
    await http.put(
      Uri.parse('$chatApiBase/api/me/send-effect'),
      headers: headers,
      body: jsonEncode({'enabled': enabled}),
    );
  } catch (_) {}
}
