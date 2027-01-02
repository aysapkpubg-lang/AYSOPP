import 'dart:convert';

import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// فرق الساعة بين الجهاز والخادم بالميلي ثانية (الخادم = الجهاز + الفرق). null عند الفشل
Future<int?> fetchServerOffset() async {
  try {
    final before = DateTime.now().millisecondsSinceEpoch;
    final res = await http
        .get(Uri.parse('$chatApiBase/api/time'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 10));
    final after = DateTime.now().millisecondsSinceEpoch;
    if (res.statusCode != 200) return null;
    final serverNow = (jsonDecode(res.body) as Map)['now'] as num;
    // نعتبر وقت الجهاز في منتصف الطلب، لتقليل أثر زمن الشبكة
    return serverNow.toInt() - ((before + after) ~/ 2);
  } catch (_) {
    return null;
  }
}
