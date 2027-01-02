import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../screens/pm_chat.dart' show pmAuthHeaders;
import 'server_auth.dart' show chatApiBase;

/// شارات التوثيق كما يعرضها الخادم
class BadgeState {
  const BadgeState({required this.isVerified, required this.goldVerified});

  final bool isVerified;
  final bool goldVerified;
}

final Map<String, BadgeState> _cache = {};

/// يزيد عند وصول شارات جديدة، ليُعاد بناء الواجهات المعتمدة عليها
final ValueNotifier<int> badgeVersion = ValueNotifier<int>(0);

/// الشارات المخزنة لمعرّف، أو null إن لم تُجلب بعد
BadgeState? cachedBadges(String uid) => _cache[uid];

/// يجلب شارات عدة معرّفات دفعة واحدة ويحدّث الذاكرة. لا يرمي خطأ
Future<void> fetchBadges(Iterable<String> uids) async {
  final list = uids.where((u) => u.isNotEmpty).toSet().toList();
  if (list.isEmpty) return;
  try {
    final res = await http.get(
      Uri.parse('$chatApiBase/api/badges?uids=${list.join(',')}'),
      headers: await pmAuthHeaders(),
    );
    if (res.statusCode != 200) return;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data.forEach((uid, v) {
      final m = v as Map<String, dynamic>;
      _cache[uid] = BadgeState(
        isVerified: m['isVerified'] == true,
        goldVerified: m['goldVerified'] == true,
      );
    });
    badgeVersion.value++;
  } catch (_) {}
}
