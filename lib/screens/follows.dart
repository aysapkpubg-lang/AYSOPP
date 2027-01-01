import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';

// نظام المتابعة
// followers/الشخص/المتابِع = true   (من يتابع هذا الشخص)
// following/الشخص/المتابَع = true   (من يتابعهم هذا الشخص)

String get _me => currentUserId()!;

/// متابعة مستخدم (ويصله إشعار «بدأ بمتابعتك» في صندوق الإشعارات)
Future<void> followUser(String uid) {
  if (uid == _me) return Future.value();
  return FirebaseDatabase.instance.ref().update({
    'followers/$uid/$_me': true,
    'following/$_me/$uid': true,
    'follow_notifs/$uid/$_me': {'time': ServerValue.timestamp},
  });
}

/// إلغاء متابعة مستخدم (يختفي إشعار المتابعة عنده)
Future<void> unfollowUser(String uid) {
  return FirebaseDatabase.instance.ref().update({
    'followers/$uid/$_me': null,
    'following/$_me/$uid': null,
    'follow_notifs/$uid/$_me': null,
  });
}

/// هل أتابع هذا المستخدم؟
Stream<bool> watchIsFollowing(String uid) {
  return FirebaseDatabase.instance
      .ref('following/$_me/$uid')
      .onSaved
      .map((e) => e.snapshot.exists);
}

int _countOf(DatabaseEvent e) {
  final v = e.snapshot.value;
  return v is Map ? v.length : 0;
}

/// عدد متابعي المستخدم
Stream<int> watchFollowersCount(String uid) {
  return FirebaseDatabase.instance
      .ref('followers/$uid')
      .onSaved
      .map(_countOf);
}

/// عدد من يتابعهم المستخدم
Stream<int> watchFollowingCount(String uid) {
  return FirebaseDatabase.instance
      .ref('following/$uid')
      .onSaved
      .map(_countOf);
}

/// عدد الأصدقاء (متابعة متبادلة). يُرجع خطأً إن كانت إحدى القائمتين مخفية.
Stream<int> watchFriendsCount(String uid) {
  final db = FirebaseDatabase.instance;
  late final StreamController<int> c;
  StreamSubscription<DatabaseEvent>? s1;
  StreamSubscription<DatabaseEvent>? s2;
  Set<String>? followers;
  Set<String>? following;
  Set<String> keys(DatabaseEvent e) {
    final v = e.snapshot.value;
    return v is Map ? v.keys.map((k) => '$k').toSet() : <String>{};
  }

  void emit() {
    if (followers != null && following != null && !c.isClosed) {
      c.add(followers!.intersection(following!).length);
    }
  }

  void fail(Object err) {
    if (!c.isClosed) c.addError(err);
  }

  c = StreamController<int>(
    onListen: () {
      s1 = db.ref('followers/$uid').onSaved.listen((e) {
        followers = keys(e);
        emit();
      }, onError: fail);
      s2 = db.ref('following/$uid').onSaved.listen((e) {
        following = keys(e);
        emit();
      }, onError: fail);
    },
    onCancel: () {
      s1?.cancel();
      s2?.cancel();
    },
  );
  return c.stream;
}

/// هل بيني وبين هذا المستخدم صداقة؟ (نتابع بعضنا)
Stream<bool> watchIsFriend(String uid) {
  final db = FirebaseDatabase.instance;
  late final StreamController<bool> c;
  StreamSubscription<DatabaseEvent>? s1;
  StreamSubscription<DatabaseEvent>? s2;
  bool? iFollow;
  bool? heFollows;
  void emit() {
    if (iFollow != null && heFollows != null && !c.isClosed) {
      c.add(iFollow! && heFollows!);
    }
  }

  c = StreamController<bool>(
    onListen: () {
      s1 = db.ref('following/$_me/$uid').onSaved.listen((e) {
        iFollow = e.snapshot.exists;
        emit();
      }, onError: (_) {});
      s2 = db.ref('following/$uid/$_me').onSaved.listen((e) {
        heFollows = e.snapshot.exists;
        emit();
      }, onError: (_) {});
    },
    onCancel: () {
      s1?.cancel();
      s2?.cancel();
    },
  );
  return c.stream;
}

/// إعداد خصوصية قوائم المتابعة: true = ظاهرة للآخرين (الافتراضي)
/// key: 'followers' (المتابعون) أو 'following' (من أتابعهم)
Future<void> setFollowPrivacy(String key, bool visible) {
  return FirebaseDatabase.instance
      .ref('follow_privacy/$_me/$key')
      .set(visible);
}
