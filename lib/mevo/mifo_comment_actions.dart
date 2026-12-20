import 'package:firebase_database/firebase_database.dart';

import '../mivo/mivo_firebase.dart';

/// عمليات التعليقات التي تُنفَّذ من خارج نافذة التعليقات، مثل تبويب الإشعارات.
/// تستخدم قاعدة ميفو فقط، وتتبع نفس قواعد الإشعارات المستخدمة في نافذة التعليقات.
class MifoCommentActions {
  /// رد على تعليق أو رد. الرد يُحفظ تحت التعليق الأصلي حتى يبقى الشكل مسطحاً.
  static Future<void> reply({
    required String videoId,
    required String targetCommentId,
    required String text,
  }) async {
    await MivoFirebase.init();
    final db = MivoFirebase.db!;
    final uid = MivoFirebase.currentUid ?? '';
    if (uid.isEmpty) throw StateError('لا يوجد حساب مسجّل');

    final targetSnap = await db.ref('mivo_comments/$videoId/$targetCommentId').get();
    final target = targetSnap.value;
    if (target is! Map) throw StateError('التعليق لم يعد موجوداً');

    final targetUid = '${target['uid'] ?? ''}';
    final targetReplyTo = target['replyTo'];
    final topId = targetReplyTo is String && targetReplyTo.isNotEmpty
        ? targetReplyTo
        : targetCommentId;

    final newRef = db.ref('mivo_comments/$videoId').push();
    await newRef.set({
      'uid': uid,
      'text': text,
      'time': ServerValue.timestamp,
      'replyTo': topId,
    });

    // إشعار صاحب التعليق الذي رددت عليه (ولا إشعار عند الرد على نفسك)
    if (targetUid.isNotEmpty && targetUid != uid) {
      await db.ref('mivo_notifications/$targetUid').push().set({
        'type': 'reply',
        'fromUid': uid,
        'videoId': videoId,
        'commentId': newRef.key,
        'text': text,
        'time': ServerValue.timestamp,
        'read': false,
      });
    }

    // إشعار صاحب الفيديو، ولا يتكرر إن كان هو نفسه من وصله إشعار الرد
    final ownerSnap = await db.ref('mivo_videos/$videoId/ownerId').get();
    final owner = ownerSnap.value;
    if (owner is String && owner.isNotEmpty && owner != uid && owner != targetUid) {
      await db.ref('mivo_notifications/$owner').push().set({
        'type': 'comment',
        'fromUid': uid,
        'videoId': videoId,
        'commentId': newRef.key,
        'text': text,
        'time': ServerValue.timestamp,
        'read': false,
      });
    }
  }

  /// إعجاب أو إلغاء إعجاب بتعليق أو رد
  static Future<void> toggleLike({
    required String videoId,
    required String commentId,
    required String uid,
    required bool liked,
  }) async {
    await MivoFirebase.init();
    final ref = MivoFirebase.db!.ref('mivo_comment_likes/$videoId/$commentId/$uid');
    if (liked) {
      await ref.remove();
    } else {
      await ref.set(true);
    }
  }
}
