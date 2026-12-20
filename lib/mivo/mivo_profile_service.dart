import 'dart:typed_data';

import 'package:firebase_database/firebase_database.dart';

import '../mivo/blomp_uploader.dart';
import '../mivo/mivo_firebase.dart';

/// تعديل الملف الشخصي في ميفو: الاسم كل 5 أيام، واليوز كل 14 يوماً، والصورة في Blomp.
/// القواعد في Firebase تفرض المدد نفسها، وهذه الخدمة تعرضها على المستخدم فقط.
class MivoProfileService {
  MivoProfileService._();

  static const Duration nameCooldown = Duration(days: 5);
  static const Duration usernameCooldown = Duration(days: 14);

  /// الوقت المتبقي قبل السماح بتغيير الاسم، أو null إن كان مسموحاً الآن.
  static Duration? nameWait(int? lastChangeMs) =>
      _wait(lastChangeMs, nameCooldown);

  /// الوقت المتبقي قبل السماح بتغيير اليوز، أو null إن كان مسموحاً الآن.
  static Duration? usernameWait(int? lastChangeMs) =>
      _wait(lastChangeMs, usernameCooldown);

  static Duration? _wait(int? lastChangeMs, Duration cooldown) {
    if (lastChangeMs == null) return null;
    final allowedAt =
        DateTime.fromMillisecondsSinceEpoch(lastChangeMs).add(cooldown);
    final left = allowedAt.difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  static Future<DatabaseReference> _user(String uid) async =>
      (await MivoFirebase.database).ref('mivo_users/$uid');

  /// الحقول العامة (الاسم واليوز والصورة) تُكتب أيضاً في mivo_public_users،
  /// لأن mivo_users لا يقرأها إلا صاحبها.
  static Future<DatabaseReference> _publicUser(String uid) async =>
      (await MivoFirebase.database).ref('mivo_public_users/$uid');

  /// ينسخ الحقول العامة من الملف الخاص إلى العام، مرة واحدة لكل تشغيل للتطبيق.
  /// يفيد الحسابات القديمة التي أُنشئت قبل وجود mivo_public_users.
  static bool _synced = false;
  static Future<void> syncPublicProfileOnce(String uid) async {
    if (_synced) return;
    _synced = true;
    try {
      final db = await MivoFirebase.database;
      final snap = await db.ref('mivo_users/$uid').get();
      final raw = snap.value;
      if (raw is! Map) return;
      final pub = <String, Object?>{};
      for (final field in ['name', 'username', 'avatarKey', 'avatarUpdatedAt']) {
        if (raw[field] != null) pub[field] = raw[field];
      }
      if (pub.isEmpty) return;
      await db.ref('mivo_public_users/$uid').update(pub);
    } catch (_) {
      // لا يوقف التطبيق إن فشلت المزامنة، وتُعاد في التشغيل التالي
      _synced = false;
    }
  }

  /// يغيّر الاسم ويسجّل وقت التغيير. يرمي استثناء إن رفضته القواعد.
  static Future<void> changeName(String uid, String name) async {
    final ref = await _user(uid);
    await ref.update({
      'name': name,
      'lastNameChangeAt': ServerValue.timestamp,
    });
    final pub = await _publicUser(uid);
    await pub.update({'name': name});
  }

  /// يغيّر اليوز. يعيد null عند النجاح، أو رسالة خطأ بالعربية.
  static Future<String?> changeUsername({
    required String uid,
    required String oldUsername,
    required String newUsername,
  }) async {
    if (newUsername == oldUsername) return null;
    final db = await MivoFirebase.database;

    final claimSnap = await db.ref('mivo_usernames/$newUsername').get();
    final owner = claimSnap.value;
    if (owner != null && owner != uid) {
      return 'اليوز مستخدم بالفعل، اختر يوزراً آخر';
    }

    final oldSnap = await db.ref('mivo_usernames/$oldUsername').get();

    final updates = <String, Object?>{
      'mivo_usernames/$newUsername': uid,
      'mivo_users/$uid/username': newUsername,
      'mivo_users/$uid/lastUsernameChangeAt': ServerValue.timestamp,
      'mivo_public_users/$uid/username': newUsername,
    };
    if (oldSnap.value == uid) {
      updates['mivo_usernames/$oldUsername'] = null;
    }

    try {
      await db.ref().update(updates);
      return null;
    } catch (_) {
      return 'تعذر تغيير اليوز، ربما استخدمه شخص آخر للتو';
    }
  }

  /// يرفع الصورة إلى Blomp ويحفظ مسارها ووقت التحديث في الملف الشخصي.
  static Future<void> uploadAvatar(String uid, Uint8List jpegBytes) async {
    final key = avatarKeyFor(uid);
    await BlompUploader.upload(
      key: key,
      bytes: jpegBytes,
      contentType: 'image/jpeg',
    );
    final ref = await _user(uid);
    final avatarUpdatedAt = DateTime.now().millisecondsSinceEpoch;
    await ref.update({
      'avatarKey': key,
      'avatarUpdatedAt': avatarUpdatedAt,
    });
    final pub = await _publicUser(uid);
    await pub.update({
      'avatarKey': key,
      'avatarUpdatedAt': avatarUpdatedAt,
    });
  }

  static String avatarKeyFor(String uid) => 'mivo/avatars/$uid.jpg';

  static final Map<String, _SignedUrl> _urlCache = {};

  /// رابط موقّع مؤقت للصورة، صالح لأسبوع (الحد الأقصى في SigV4).
  /// يُخزَّن في الذاكرة ستة أيام ثم يُعاد توليده، ويتغيّر مع تغيير الصورة.
  static Future<String> avatarUrlFor(String key, int version) async {
    final cacheKey = '$key|$version';
    final cached = _urlCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.validUntil)) {
      return cached.url;
    }
    final url = await BlompUploader.presignGet(key, expiresSeconds: 604800);
    _urlCache[cacheKey] = _SignedUrl(
      url,
      DateTime.now().add(const Duration(days: 6)),
    );
    return url;
  }
}

class _SignedUrl {
  const _SignedUrl(this.url, this.validUntil);
  final String url;
  final DateTime validUntil;
}
