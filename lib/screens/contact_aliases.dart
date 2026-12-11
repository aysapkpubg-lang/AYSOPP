import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// أسماء جهات الاتصال: اسم مستعار يضعه صاحب الحساب لأي شخص
// يُخزَّن محلياً على هذا الجهاز فقط (مشفّراً) ولا يصل إلى قاعدة البيانات ولا يراه الطرف الآخر

class ContactAliases {
  ContactAliases._();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  static const int maxLength = 40;

  /// الأسماء المستعارة الحالية: معرّف المستخدم ← الاسم المستعار
  static final ValueNotifier<Map<String, String>> map =
      ValueNotifier<Map<String, String>>({});

  static String? _loadedFor;

  static String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  static String _key(String uid) => 'contact_aliases_$uid';

  /// يُستدعى بعد تسجيل الدخول لتحميل أسماء الحساب الحالي
  static Future<void> load() async {
    final uid = _uid;
    if (uid == null) {
      map.value = {};
      _loadedFor = null;
      return;
    }
    try {
      final raw = await _storage.read(key: _key(uid));
      final decoded = raw == null ? {} : jsonDecode(raw);
      map.value = decoded is Map
          ? decoded.map((k, v) => MapEntry('$k', '$v'))
          : <String, String>{};
    } catch (_) {
      map.value = {};
    }
    _loadedFor = uid;
  }

  /// الاسم الذي يُعرض لي: المستعار إن وُجد، وإلا الاسم الأصلي
  static String displayName(String uid, String realName) {
    final alias = map.value[uid];
    return (alias != null && alias.isNotEmpty) ? alias : realName;
  }

  static bool hasAlias(String uid) => (map.value[uid] ?? '').isNotEmpty;

  static Future<void> _persist(Map<String, String> next) async {
    final uid = _uid;
    if (uid == null) return;
    map.value = next;
    await _storage.write(key: _key(uid), value: jsonEncode(next));
  }

  /// تعيين أو تعديل اسم مستعار
  static Future<void> setAlias(String uid, String alias) async {
    final clean = alias.trim();
    final next = Map<String, String>.from(map.value);
    if (clean.isEmpty) {
      next.remove(uid);
    } else {
      next[uid] = clean.length > maxLength ? clean.substring(0, maxLength) : clean;
    }
    await _persist(next);
  }

  /// إزالة الاسم المستعار والعودة للاسم الأصلي
  static Future<void> removeAlias(String uid) async {
    final next = Map<String, String>.from(map.value)..remove(uid);
    await _persist(next);
  }

  static bool get loaded => _loadedFor != null && _loadedFor == _uid;
}

/// نافذة تعيين/تعديل/إزالة الاسم المستعار لشخص
Future<void> showContactAliasDialog(
  BuildContext context,
  String uid,
  String realName,
) async {
  final current = ContactAliases.map.value[uid] ?? '';
  final controller = TextEditingController(text: current);
  final messenger = ScaffoldMessenger.of(context);

  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('اسم مستعار'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الاسم الأصلي: $realName',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: ContactAliases.maxLength,
              decoration: InputDecoration(
                hintText: 'اكتب الاسم الذي تريده',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const Text(
              'يظهر لك وحدك، ويُحفظ على هذا الجهاز فقط.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (current.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, '__remove__'),
              child: const Text('إزالة', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (result == null) return;

  if (result == '__remove__') {
    await ContactAliases.removeAlias(uid);
    messenger.showSnackBar(const SnackBar(content: Text('تمت إزالة الاسم المستعار')));
  } else {
    await ContactAliases.setAlias(uid, result);
    messenger.showSnackBar(const SnackBar(content: Text('تم حفظ الاسم المستعار')));
  }
}
