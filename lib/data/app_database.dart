// يختار التنفيذ حسب المنصة:
// الأندرويد وiOS وسطح المكتب: قاعدة Drift الأصلية.
// الويب: نسخة فارغة لا تخزّن شيئاً، لأن SQLite لا يعمل على الويب.
export 'app_database_web.dart'
    if (dart.library.io) 'app_database_native.dart';
