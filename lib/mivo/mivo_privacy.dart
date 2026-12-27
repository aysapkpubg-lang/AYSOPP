import 'mivo_firebase.dart';

/// خصوصية ميفو: mivo_privacy/<uid>/{hideFollowers, hideFollowing}
/// غياب القيمة يعني أن القائمة ظاهرة.
class MivoPrivacy {
  const MivoPrivacy({this.hideFollowers = false, this.hideFollowing = false});

  final bool hideFollowers;
  final bool hideFollowing;

  /// يُستدعى بعد تهيئة ميفو فقط.
  static Stream<MivoPrivacy> watch(String uid) =>
      MivoFirebase.db!.ref('mivo_privacy/$uid').onValue.map((e) {
        final raw = e.snapshot.value;
        final Map data = raw is Map ? raw : const {};
        return MivoPrivacy(
          hideFollowers: data['hideFollowers'] == true,
          hideFollowing: data['hideFollowing'] == true,
        );
      });

  /// [field] إما hideFollowers أو hideFollowing، ولصاحب الحساب فقط.
  static Future<void> set(String field, bool hidden) async {
    final uid = MivoFirebase.currentUid;
    if (uid == null) return;
    await MivoFirebase.db!.ref('mivo_privacy/$uid/$field').set(hidden);
  }
}
