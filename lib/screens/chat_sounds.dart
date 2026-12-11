import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'unread.dart' show ServerClock;

/// أصوات المحادثة. النغمات والإعداد في أندرويد (ChatSoundPlayer.java)
class ChatSounds {
  ChatSounds._();

  static const MethodChannel _channel = MethodChannel('aysopp/sounds');
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      enabled.value =
          await _channel.invokeMethod<bool>('isEnabled') ?? true;
    } catch (_) {}
  }

  static Future<void> setEnabled(bool value) async {
    enabled.value = value;
    try {
      await _channel.invokeMethod('setEnabled', {'value': value});
    } catch (_) {}
  }

  static void sent() => _play('send');
  static void received() => _play('receive');

  static void _play(String kind) {
    // على المنصات التي لا تدعم القناة (iOS حالياً) يُتجاهل بصمت
    _channel.invokeMethod('play', {'kind': kind}).catchError((_) => null);
  }
}

/// يكتشف الرسائل الجديدة الواردة في محادثة مفتوحة، دون رنين للرسائل القديمة
class IncomingSoundTracker {
  final Set<String> _seen = {};
  bool _ready = false;

  void check(List<Map<String, dynamic>> list, String myUid) {
    var fresh = false;
    for (final m in list) {
      final isNew = _seen.add('${m['id']}');
      final time = m['time'];
      if (isNew &&
          _ready &&
          m['sender'] != myUid &&
          time is num &&
          ServerClock.now() - time.toInt() < 15000) {
        fresh = true;
      }
    }
    _ready = true;
    final state = WidgetsBinding.instance.lifecycleState;
    if (fresh && (state == null || state == AppLifecycleState.resumed)) {
      ChatSounds.received();
    }
  }
}
