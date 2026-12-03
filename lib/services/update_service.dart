import 'package:firebase_database/firebase_database.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// نتيجة فحص التحديث
class UpdateInfo {
  final String latestVersion;
  final String updateUrl;
  final List<String> changelog;
  final bool force;

  const UpdateInfo({
    required this.latestVersion,
    required this.updateUrl,
    required this.changelog,
    required this.force,
  });
}

class UpdateService {
  /// نص حالة آخر فحص، يظهر مؤقتاً للتشخيص
  static String status = 'لم يُفحص بعد';

  /// يقرأ app_config/version من Realtime Database ويقارن بإصدار التطبيق الحالي.
  /// يرجع null إذا لا يوجد تحديث أو حدث خطأ (حتى لا يتعطل التطبيق).
  static Future<UpdateInfo?> check() async {
    try {
      final snap =
          await FirebaseDatabase.instance.ref('app_config/version').get();
      if (!snap.exists || snap.value is! Map) {
        status = 'لا توجد بيانات في app_config/version';
        return null;
      }

      final data = Map<String, dynamic>.from(snap.value as Map);
      final latest = (data['latestVersion'] ?? '').toString();
      final minimum = (data['minimumVersion'] ?? '').toString();
      final url = (data['updateUrl'] ?? '').toString();
      final forceFlag = data['forceUpdate'] == true;

      final rawChangelog = data['changelog'];
      final changelog = rawChangelog is List
          ? rawChangelog.map((e) => e.toString()).toList()
          : <String>[];

      final info = await PackageInfo.fromPlatform();
      final current = info.version;

      final needsUpdate = latest.isNotEmpty && _compare(current, latest) < 0;
      status = 'الحالي $current، المتاح $latest، تحديث: $needsUpdate';
      if (!needsUpdate) return null;

      final mustForce = forceFlag ||
          (minimum.isNotEmpty && _compare(current, minimum) < 0);
      status =
          'الحالي $current، المتاح $latest، إجباري: $mustForce (forceUpdate=$forceFlag، الأدنى=$minimum)';

      return UpdateInfo(
        latestVersion: latest,
        updateUrl: url,
        changelog: changelog,
        force: mustForce,
      );
    } catch (e) {
      status = 'خطأ في الفحص: $e';
      return null;
    }
  }

  /// مقارنة رقمية بين نسختين مثل 1.2.10 و 1.3.0
  /// ترجع -1 إذا a أقدم، و 0 إذا متساويتان، و 1 إذا a أحدث
  static int _compare(String a, String b) {
    List<int> parse(String v) {
      final core = v.split('+').first.split('-').first;
      return core.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x < y ? -1 : 1;
    }
    return 0;
  }
}
