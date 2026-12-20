import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// حالة الاتصال بقاعدة البيانات. يعتمد على .info/connected الذي توفره Firebase
/// نفسها، فلا يحتاج مكتبة إضافية. ويعكس قدرة التطبيق على الوصول إلى الخادم.
class ConnectionStatus {
  ConnectionStatus._();

  static final ValueNotifier<bool> connected = ValueNotifier<bool>(true);
  static StreamSubscription<DatabaseEvent>? _sub;

  // الاتصال بالإنترنت = قاعدة البيانات متصلة، أو الإنترنت نفسه يعمل بفحص مباشر.
  // أحياناً تتأخر قاعدة البيانات في إعادة الاتصال رغم عمل الإنترنت، فلا نعرض الانقطاع.
  static bool _dbConnected = true;
  static bool _netReachable = true;
  static Timer? _probe;
  static DateTime _lastNudge = DateTime.fromMillisecondsSinceEpoch(0);

  static void _update() {
    connected.value = _dbConnected || _netReachable;
  }

  static void start() {
    _sub?.cancel();
    _sub = FirebaseDatabase.instance.ref('.info/connected').onValue.listen(
      (e) {
        _dbConnected = e.snapshot.value == true;
        if (_dbConnected) {
          _netReachable = true;
          _probe?.cancel();
          _probe = null;
        } else {
          _startProbe();
        }
        _update();
      },
      onError: (_) {},
    );
  }

  static void _startProbe() {
    if (_probe != null) return;
    _probe = Timer.periodic(const Duration(seconds: 3), (_) async {
      final ok = await _probeNet();
      if (ok != _netReachable) {
        _netReachable = ok;
        _update();
      }
      // الإنترنت يعمل والقاعدة متأخرة: نطلب إعادة الاتصال تلقائياً كل 10 ثوانٍ
      if (ok && !_dbConnected &&
          DateTime.now().difference(_lastNudge) > const Duration(seconds: 10)) {
        _lastNudge = DateTime.now();
        FirebaseDatabase.instance.goOffline();
        FirebaseDatabase.instance.goOnline();
      }
    });
  }

  static Future<bool> _probeNet() async {
    try {
      final r = await http
          .get(Uri.parse('https://www.gstatic.com/generate_204'))
          .timeout(const Duration(seconds: 4));
      return r.statusCode == 204 || r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// إغلاق الاتصال ثم فتحه من جديد لإجبار المحاولة الآن
  static void retry() {
    FirebaseDatabase.instance.goOffline();
    FirebaseDatabase.instance.goOnline();
  }
}

/// يغلّف التطبيق كله ليظهر الشريط أعلى كل الشاشات
class ConnectionBannerOverlay extends StatelessWidget {
  final Widget child;

  const ConnectionBannerOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ConnectionBanner(),
        ),
      ],
    );
  }
}

/// شريط الحالة: يظهر بعد ثانيتين من الانقطاع حتى لا يومض عند فتح التطبيق،
/// ويعرض «تم استعادة الاتصال» لحظات ثم يختفي
class ConnectionBanner extends StatefulWidget {
  const ConnectionBanner({super.key});

  @override
  State<ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends State<ConnectionBanner> {
  static const Duration _graceBeforeOffline = Duration(seconds: 2);
  static const Duration _restoredDuration = Duration(seconds: 2);
  static const Duration _retryingDuration = Duration(seconds: 4);

  late bool _connected;
  bool _offlineVisible = false;
  bool _restored = false;
  bool _retrying = false;

  Timer? _graceTimer;
  Timer? _restoredTimer;
  Timer? _retryingTimer;

  @override
  void initState() {
    super.initState();
    _connected = ConnectionStatus.connected.value;
    if (!_connected) _scheduleOffline();
    ConnectionStatus.connected.addListener(_onChanged);
  }

  @override
  void dispose() {
    ConnectionStatus.connected.removeListener(_onChanged);
    _graceTimer?.cancel();
    _restoredTimer?.cancel();
    _retryingTimer?.cancel();
    super.dispose();
  }

  void _scheduleOffline() {
    _graceTimer?.cancel();
    _graceTimer = Timer(_graceBeforeOffline, () {
      if (mounted && !_connected) setState(() => _offlineVisible = true);
    });
  }

  void _onChanged() {
    final now = ConnectionStatus.connected.value;
    if (now == _connected) return;
    _connected = now;
    if (!mounted) return;

    if (!now) {
      _restoredTimer?.cancel();
      setState(() {
        _restored = false;
        _retrying = false;
      });
      _scheduleOffline();
      return;
    }

    // عاد الاتصال: إن كان الشريط ظاهراً بحالة الانقطاع نعرض رسالة الاستعادة قليلاً
    _graceTimer?.cancel();
    _retryingTimer?.cancel();
    // عاد الاتصال: إن كان الشريط ظاهراً بحالة الانقطاع نعرض رسالة الاستعادة قليلاً
    if (_offlineVisible) {
      setState(() {
        _offlineVisible = false;
        _restored = true;
        _retrying = false;
      });
      _restoredTimer?.cancel();
      _restoredTimer = Timer(_restoredDuration, () {
        if (mounted) setState(() => _restored = false);
      });
    } else {
      setState(() => _retrying = false);
    }
  }

  void _retry() {
    setState(() => _retrying = true);
    ConnectionStatus.retry();
    _retryingTimer?.cancel();
    _retryingTimer = Timer(_retryingDuration, () {
      if (mounted) setState(() => _retrying = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _offlineVisible || _restored;
    final restoredNow = _restored;

    final color = restoredNow ? const Color(0xFF2EAD8F) : const Color(0xFFD9485A);
    final message = restoredNow
        ? 'تم استعادة الاتصال'
        : (_retrying ? 'جارٍ إعادة الاتصال…' : 'انقطع الاتصال بالإنترنت');
    final icon = restoredNow
        ? Icons.check_circle_rounded
        : (_retrying ? null : Icons.wifi_off_rounded);

    return SafeArea(
      bottom: false,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Material(
                color: color,
                elevation: 4,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      if (_retrying)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        Icon(icon, color: Colors.white, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          message,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!restoredNow && !_retrying)
                        TextButton(
                          onPressed: _retry,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('إعادة المحاولة'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
