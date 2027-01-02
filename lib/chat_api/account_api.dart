import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// يحذف بيانات الحساب من الخادم (الجلسات والبيانات الشخصية والعضويات). يعيد true عند النجاح
Future<bool> deleteAccountOnServer() async {
  try {
    final res = await http
        .delete(Uri.parse('$chatApiBase/api/me/account'), headers: await pmAuthHeaders())
        .timeout(const Duration(seconds: 20));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}
