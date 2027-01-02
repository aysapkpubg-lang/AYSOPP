import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'unread.dart';

/// حذف المنتهي (أقدم من 71 ساعة من وقت الإرسال بحسب ساعة الخادم) عند فتح التطبيق أو العودة إليه:
/// رسائل المحادثات الخاصة والجروبات، والإشعارات، والبلاغات والملاحظات.
class MessageCleanup {
  static const Duration lifetime = Duration(hours: 71);
  static bool _running = false;

  // الرسائل دائمة: لا تنتهي صلاحيتها
  static bool isExpired(Object? time, int nowMs) => false;

  /// نص الوقت المتبقي على حذف الرسالة
  static String remainingText(Object? time, int nowMs) {
    if (time is! int) return '';
    final elapsed = (nowMs - time).clamp(0, lifetime.inMilliseconds);
    final remaining = lifetime.inMilliseconds - elapsed;
    if (remaining <= 0) return 'تُحذف الآن';
    final hours = (remaining / Duration.millisecondsPerHour).ceil();
    return 'تُحذف خلال $hours ساعة';
  }

  /// وقت إرسال الرسالة بنظام 12 ساعة مع الدقائق، مثل 3:05 م.
  /// وبعد مرور 24 ساعة يظهر بدله: منذ يوم / منذ يومين / منذ 3 أيام
  static String sentTime(Object? time, [int? nowMs]) {
    if (time is! int) return '';
    final now = nowMs ?? ServerClock.now();
    final days = (now - time) ~/ Duration.millisecondsPerDay;
    if (days >= 1) {
      if (days == 1) return 'منذ يوم';
      if (days == 2) return 'منذ يومين';
      if (days <= 10) return 'منذ $days أيام';
      return 'منذ $days يوماً';
    }
    final d = DateTime.fromMillisecondsSinceEpoch(time);
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour < 12 ? 'ص' : 'م'}';
  }

  static Future<int> _cutoff() async {
    // وقت الخادم
    int offset = 0;
    try {
      final o =
          await FirebaseDatabase.instance.ref('.info/serverTimeOffset').get();
      if (o.value is num) offset = (o.value as num).toInt();
    } catch (_) {}
    return DateTime.now().millisecondsSinceEpoch +
        offset -
        lifetime.inMilliseconds;
  }

  static Future<void> _purge(DatabaseReference msgsRef, int cutoff) async {
    try {
      // الرسائل التي وقتها أقدم من الحد المسموح فقط
      final snap = await msgsRef.orderByChild('time').endAt(cutoff).get();
      final raw = snap.value;
      if (raw is! Map) return;

      for (final id in raw.keys) {
        final time = (raw[id] is Map) ? (raw[id] as Map)['time'] : null;
        if (time is! int || time > cutoff) continue;
        // قد ترفض قواعد الأمان الحذف، فنتجاهل الخطأ
        await msgsRef.child(id as String).remove().catchError((_) {});
      }
    } catch (_) {
      // نكمل مع المحادثة التالية
    }
  }

  /// حذف الرسائل المنتهية من جروب واحد
  static Future<void> purgeGroup(String gid) async {
    await _purge(
      FirebaseDatabase.instance.ref('group_messages/$gid'),
      await _cutoff(),
    );
  }

  /// عقدة فيها time في كل عنصر: يُحذف المنتهي فقط
  static Future<void> _purgeFlat(DatabaseReference ref, int cutoff) async {
    try {
      final raw = (await ref.orderByChild('time').endAt(cutoff).get()).value;
      if (raw is! Map) return;
      for (final id in raw.keys) {
        final v = raw[id];
        final t = v is Map ? v['time'] : null;
        if (t is! int || t > cutoff) continue;
        await ref.child('$id').remove().catchError((_) {});
      }
    } catch (_) {}
  }

  /// بلاغاتي أو ملاحظاتي المنتهية
  static Future<void> _purgeOwn(DatabaseReference ref, String ownerField,
      String uid, int cutoff) async {
    try {
      final raw =
          (await ref.orderByChild(ownerField).equalTo(uid).get()).value;
      if (raw is! Map) return;
      for (final id in raw.keys) {
        final v = raw[id];
        final t = v is Map ? v['time'] : null;
        if (t is! int || t > cutoff) continue;
        await ref.child('$id').remove().catchError((_) {});
      }
    } catch (_) {}
  }

  static Future<void> run() async {
    // الرسائل دائمة: لا حذف تلقائي
    return;
    if (_running) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _running = true;
    try {
      final db = FirebaseDatabase.instance;
      final cutoff = await _cutoff();

      // كل محادثات المستخدم الخاصة
      try {
        final chats = (await db.ref('user_chats/${user.uid}').get()).value;
        if (chats is Map) {
          for (final chatId in chats.keys) {
            await _purge(db.ref('chats/$chatId/messages'), cutoff);
          }
        }
      } catch (_) {}

      // الجروبات التي أنا عضو فيها
      try {
        final mine = (await db.ref('user_groups/${user.uid}').get()).value;
        if (mine is Map) {
          for (final gid in mine.keys) {
            await _purge(db.ref('group_messages/$gid'), cutoff);
          }
        }
      } catch (_) {}

      // الإشعارات العامة وإشعاراتي الخاصة، وبلاغاتي وملاحظاتي
      await _purgeFlat(db.ref('notifications_all'), cutoff);
      await _purgeFlat(db.ref('user_notifications/${user.uid}'), cutoff);
      await _purgeOwn(db.ref('reports'), 'reporterUid', user.uid, cutoff);
      await _purgeOwn(db.ref('feedback'), 'uid', user.uid, cutoff);
    } finally {
      _running = false;
    }
  }
}
