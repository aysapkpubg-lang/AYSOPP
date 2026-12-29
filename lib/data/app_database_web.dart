/// نسخة الويب من قاعدة البيانات المحلية.
/// الويب لا يدعم SQLite الأصلي، لذلك تبقى الواجهة نفسها بلا تخزين:
/// كل قراءة تعيد "فارغاً" وكل كتابة لا تفعل شيئاً، فيعتمد التطبيق على البيانات الحية من Firebase.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  // نفس الثابت في النسخة الأصلية حتى لا تختلف الشاشات
  static const int keepForeverAfterMs = 70 * 60 * 60 * 1000;

  Future<Object?> snapshot(String path) async => null;

  Future<void> saveSnapshot(String path, Object? value) async {}

  Future<({Object data, String? avatar})?> cachedUser(String uid) async =>
      null;

  Future<void> saveUser(String uid, Object data, String? avatar,
      {bool keepAvatar = false}) async {}

  Future<void> deleteMessage(String owner, String chatId, String msgId) async {}

  Future<List<Map<String, dynamic>>> messages(String owner, String chatId,
          {int limit = 2000}) async =>
      const [];

  Future<void> saveMessages(
      String owner, String chatId, List<Map<String, dynamic>> list,
      {required bool complete}) async {}

  Future<List<MapEntry<String, Map<String, dynamic>>>> homeChats(
          String owner) async =>
      const [];

  Future<void> saveHomeChats(
      String owner, List<MapEntry<String, Map<String, dynamic>>> chats) async {}
}
