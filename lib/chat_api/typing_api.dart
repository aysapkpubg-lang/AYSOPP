import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// يرسل للطرف الآخر أنني "أكتب الآن" أو توقفت. لا يُخزَّن شيء، والخادم يبثه فوراً
Future<void> sendTypingToServer(String otherUid, bool typing) async {
  try {
    await http.post(
      Uri.parse('$chatApiBase/api/chat/$otherUid/typing'),
      headers: {...await pmAuthHeaders(), 'Content-Type': 'application/json'},
      body: '{"typing":$typing}',
    );
  } catch (_) {}
}
