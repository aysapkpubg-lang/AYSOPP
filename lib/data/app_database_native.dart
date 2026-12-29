import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

/// قاعدة البيانات المحلية (Drift). SQL مباشر لأنه لا يوجد build_runner.
class AppDatabase extends GeneratedDatabase {
  AppDatabase._(super.executor);

  static final AppDatabase instance = AppDatabase._(LazyDatabase(() async {
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }
    final dir = await getApplicationSupportDirectory();
    return NativeDatabase(File('${dir.path}/aysopp.sqlite'));
  }));

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => 4;

  // نسخ دائمة من القوائم والبيانات الأخرى، بمسارها في قاعدة البيانات
  static const _snapshotsTable =
      'CREATE TABLE snapshots (path TEXT PRIMARY KEY, data TEXT NOT NULL)';

  Future<Object?> snapshot(String path) async {
    final rows = await customSelect(
      'SELECT data FROM snapshots WHERE path = ?',
      variables: [Variable<String>(path)],
    ).get();
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first.read<String>('data'));
  }

  Future<void> saveSnapshot(String path, Object? value) => value == null
      ? customStatement('DELETE FROM snapshots WHERE path = ?', [path])
      : customStatement(
          'INSERT OR REPLACE INTO snapshots (path, data) VALUES (?, ?)',
          [path, jsonEncode(value)],
        );

  static const _messagesTable = 'CREATE TABLE messages ('
      'owner TEXT NOT NULL, chat_id TEXT NOT NULL, msg_id TEXT NOT NULL, '
      'time INTEGER NOT NULL, data TEXT NOT NULL, '
      'PRIMARY KEY (owner, chat_id, msg_id))';

  // بيانات المستخدم وصورته الشخصية (عامة لكل الحسابات على الجهاز)
  static const _usersTable = 'CREATE TABLE users ('
      'uid TEXT PRIMARY KEY, data TEXT NOT NULL, avatar TEXT)';

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (_) async {
          await customStatement(
            'CREATE TABLE home_chats ('
            'owner TEXT NOT NULL, chat_id TEXT NOT NULL, '
            'partner TEXT NOT NULL, updated_at INTEGER NOT NULL, '
            'PRIMARY KEY (owner, chat_id))',
          );
          await customStatement(_messagesTable);
          await customStatement(_usersTable);
          await customStatement(_snapshotsTable);
        },
        onUpgrade: (_, from, __) async {
          if (from < 2) await customStatement(_messagesTable);
          if (from < 3) await customStatement(_usersTable);
          if (from < 4) await customStatement(_snapshotsTable);
        },
      );

  // بيانات المستخدم المحفوظة (users/uid) وصورته Base64 إن وُجدت
  Future<({Object data, String? avatar})?> cachedUser(String uid) async {
    final rows = await customSelect(
      'SELECT data, avatar FROM users WHERE uid = ?',
      variables: [Variable<String>(uid)],
    ).get();
    if (rows.isEmpty) return null;
    final r = rows.first;
    return (
      data: jsonDecode(r.read<String>('data')) as Object,
      avatar: r.readNullable<String>('avatar'),
    );
  }

  // [keepAvatar]: الصورة لم تصل من الخادم بعد، فلا نمسح المحفوظة
  Future<void> saveUser(String uid, Object data, String? avatar,
          {bool keepAvatar = false}) =>
      customStatement(
        'INSERT INTO users (uid, data, avatar) VALUES (?, ?, ?) '
        'ON CONFLICT(uid) DO UPDATE SET data = excluded.data'
        '${keepAvatar ? '' : ', avatar = excluded.avatar'}',
        [uid, jsonEncode(data), avatar],
      );

  // الخادم يحذف الرسالة بعد 71 ساعة، أما نسخة الجهاز فتبقى دائماً.
  // ما تجاوز 70 ساعة لا تحذفه المزامنة (هامش لفرق الساعات).
  static const int keepForeverAfterMs = 70 * 60 * 60 * 1000;

  // حذف رسالة واحدة من الجهاز (عند حذف المستخدم لرسالة لم تعد على الخادم)
  Future<void> deleteMessage(String owner, String chatId, String msgId) =>
      customStatement(
        'DELETE FROM messages WHERE owner = ? AND chat_id = ? AND msg_id = ?',
        [owner, chatId, msgId],
      );

  // الرسائل المحفوظة، مرتبة من الأقدم للأحدث
  Future<List<Map<String, dynamic>>> messages(String owner, String chatId,
      {int limit = 2000}) async {
    final rows = await customSelect(
      'SELECT data FROM messages WHERE owner = ? AND chat_id = ? '
      'ORDER BY time DESC LIMIT ?',
      variables: [
        Variable<String>(owner),
        Variable<String>(chatId),
        Variable<int>(limit),
      ],
    ).get();
    return [
      for (final r in rows.reversed)
        Map<String, dynamic>.from(jsonDecode(r.read<String>('data')) as Map),
    ];
  }

  /// [complete] تعني أن [list] هي المحادثة كاملة من الخادم.
  /// وإلا تُستبدل الفترة التي تغطيها فقط وتبقى الرسائل الأقدم.
  Future<void> saveMessages(
      String owner, String chatId, List<Map<String, dynamic>> list,
      {required bool complete}) {
    if (list.isEmpty && !complete) return Future.value();
    return transaction(() async {
      var since = complete ? 0 : (list.first['time'] ?? 0) as int;
      final cutoff =
          DateTime.now().millisecondsSinceEpoch - keepForeverAfterMs;
      if (since < cutoff) since = cutoff;
      await customStatement(
          'DELETE FROM messages WHERE owner = ? AND chat_id = ? '
          'AND time >= ?',
          [owner, chatId, since]);
      for (final m in list) {
        await customStatement(
          'INSERT OR REPLACE INTO messages '
          '(owner, chat_id, msg_id, time, data) VALUES (?, ?, ?, ?, ?)',
          [owner, chatId, m['id'], m['time'] ?? 0, jsonEncode(m)],
        );
      }
    });
  }

  // الأحدث أولاً
  Future<List<MapEntry<String, Map<String, dynamic>>>> homeChats(
      String owner) async {
    final rows = await customSelect(
      'SELECT chat_id, partner, updated_at FROM home_chats '
      'WHERE owner = ? ORDER BY updated_at DESC',
      variables: [Variable<String>(owner)],
    ).get();
    return [
      for (final r in rows)
        MapEntry(r.read<String>('chat_id'), <String, dynamic>{
          'with': r.read<String>('partner'),
          'updatedAt': r.read<int>('updated_at'),
        }),
    ];
  }

  // استبدال القائمة كاملة حتى تختفي المحادثات المحذوفة من النسخة المحلية
  Future<void> saveHomeChats(
      String owner, List<MapEntry<String, Map<String, dynamic>>> chats) {
    return transaction(() async {
      await customStatement(
          'DELETE FROM home_chats WHERE owner = ?', [owner]);
      for (final c in chats) {
        await customStatement(
          'INSERT INTO home_chats (owner, chat_id, partner, updated_at) '
          'VALUES (?, ?, ?, ?)',
          [owner, c.key, '${c.value['with']}', c.value['updatedAt'] ?? 0],
        );
      }
    });
  }
}
