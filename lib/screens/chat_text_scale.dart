import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

/// حجم الخط داخل المحادثات والرسائل. يُحفظ لكل مستخدم في user_ui_prefs/<uid>/chat_text_scale
/// ويُحمَّل عند الدخول، والقيمة الافتراضية 1.0
class ChatTextScale {
  ChatTextScale._();

  static const double min = 0.8;
  static const double max = 1.5;

  static final ValueNotifier<double> scale = ValueNotifier<double>(1.0);

  static StreamSubscription<DatabaseEvent>? _sub;

  /// الخيارات المعروضة للمستخدم
  static const List<({String id, String label, double value})> options = [
    (id: 'small', label: 'صغير', value: 0.9),
    (id: 'normal', label: 'عادي', value: 1.0),
    (id: 'large', label: 'كبير', value: 1.15),
    (id: 'xlarge', label: 'كبير جداً', value: 1.3),
  ];

  static void start(String uid) {
    _sub?.cancel();
    _sub = FirebaseDatabase.instance
        .ref('user_ui_prefs/$uid/chat_text_scale')
        .onSaved
        .listen((e) {
      final v = e.snapshot.value;
      scale.value = v is num ? v.toDouble().clamp(min, max) : 1.0;
    }, onError: (_) {});
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
    scale.value = 1.0;
  }

  /// حفظ الاختيار؛ يتحدث التطبيق مباشرة لأن المستمع يقرأ القيمة من قاعدة البيانات
  static Future<void> save(String uid, double value) {
    scale.value = value.clamp(min, max);
    return FirebaseDatabase.instance
        .ref('user_ui_prefs/$uid/chat_text_scale')
        .set(value.clamp(min, max));
  }
}

/// يطبّق حجم الخط المختار على كل ما بداخله (الرسائل وحقل الكتابة)
class ChatTextScaleScope extends StatelessWidget {
  final Widget child;

  const ChatTextScaleScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: ChatTextScale.scale,
      builder: (context, value, _) {
        final mq = MediaQuery.of(context);
        // نضرب في مقياس النظام حتى يبقى إعداد الجهاز محترماً
        final systemScale = mq.textScaler.scale(1.0);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(systemScale * value),
          ),
          child: child,
        );
      },
    );
  }
}
