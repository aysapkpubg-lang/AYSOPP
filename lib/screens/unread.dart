import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

import '../chat_api/server_auth.dart' show chatApiBase;
import '../chat_api/chat_stream.dart';
import '../chat_api/chat_list.dart' show fetchServerChats;
import '../chat_api/server_time.dart' show fetchServerOffset;
import 'pm_chat.dart' show pmAuthHeaders;

/// مدة بقاء الرسائل والإشعارات والبلاغات والملاحظات قبل حذفها تلقائياً (71 ساعة من وقت الإرسال في الخادم)
const Duration kNoticeLifetime = Duration(hours: 71);

/// ساعة الخادم: الفرق بين ساعة الجهاز وساعة قاعدة البيانات، حتى لا يتأثر الحذف بضبط ساعة الجهاز
class ServerClock {
  ServerClock._();

  static int offset = 0;
  static bool _started = false;

  static int now() => DateTime.now().millisecondsSinceEpoch + offset;

  /// يحسب فرق الساعة من الخادم عند البدء، ثم كل 10 دقائق
  static void start() {
    if (_started) return;
    _started = true;
    _refresh();
    Timer.periodic(const Duration(minutes: 10), (_) => _refresh());
  }

  static Future<void> _refresh() async {
    final o = await fetchServerOffset();
    if (o != null) offset = o;
  }
}

/// نص العدّاد: أكثر من 99 يصبح 99+
String unreadLabel(int n) => n > 99 ? '99+' : '$n';

/// عدّادات الرسائل غير المقروءة للدردشات الخاصة والجروبات.
/// المفتاح: c:<chatId> للخاص، g:<gid> للجروب.
class Unread {
  Unread._();

  static final ValueNotifier<Map<String, int>> counts =
      ValueNotifier<Map<String, int>>(const {});
  static final ValueNotifier<int> total = ValueNotifier<int>(0);

  static String? _uid;
  static StreamSubscription<DatabaseEvent>? _chatsSub;
  static StreamSubscription<DatabaseEvent>? _groupsSub;
  static StreamSubscription<DatabaseEvent>? _readsSub;
  static Set<String> _marked = {};
  static final Map<String, StreamSubscription<DatabaseEvent>> _msgSubs = {};
  // أوقات الرسائل غير المقروءة لكل محادثة خاصة، لأن مسح السجل يغيّر العدد دون رسالة جديدة
  static final Map<String, List<int>> _privateTimes = {};
  static final Map<String, List<int>> _groupTimes = {};
  static Map<String, int> _reads = {};
  static Set<String> _groupIds = {};
  static bool _readsLoaded = false;
  static final Set<String> _markerRequested = {};
  // عدّاد الدردشات العادية يأتي من الخادم، ويُحدَّث كل 10 ثوانٍ
  static Set<String> _privateIds = {};
  static final Map<String, int> _serverCounts = {};
  // عدّاد الجروبات من الخادم، ويُحدَّث كل 10 ثوانٍ وعند حدث group
  static final Map<String, int> _groupCounts = {};
  static bool _groupPolling = false;
  static StreamSubscription<Map<String, dynamic>>? _groupEvSub;
  static Timer? _pollTimer;
  static bool _polling = false;
  static StreamSubscription<String>? _sseSub;

  static void start(String uid) {
    if (_uid == uid) return;
    stop();
    _uid = uid;
    ServerClock.start();
    final db = FirebaseDatabase.instance;

    _pollTimer ??= Timer.periodic(const Duration(seconds: 10), (_) {
      _loadPrivateList();
      _pollGroups();
    });
    _groupEvSub ??= ChatStream.groupEvents.listen((_) => _pollGroups());
    ChatStream.start();
    _sseSub ??= ChatStream.events.listen((_) => _loadPrivateList());
    // قائمة الدردشات الخاصة وعلاماتها من الخادم
    _loadPrivateList();

    _groupsSub = db.ref('user_groups/$uid').onSaved.listen((e) {
      final raw = e.snapshot.value;
      _groupIds =
          raw is Map ? raw.keys.map((k) => '$k').toSet() : <String>{};
      _sync('g', _groupIds);
    }, onError: (_) {});

    // أوقات القراءة محفوظة على الخادم، ولا حاجة لعلامات Firebase
    _readsLoaded = true;
  }

  static void stop() {
    _chatsSub?.cancel();
    _groupsSub?.cancel();
    _readsSub?.cancel();
    _chatsSub = _groupsSub = _readsSub = null;
    _marked = {};
    for (final s in _msgSubs.values) {
      s.cancel();
    }
    _msgSubs.clear();
    _privateTimes.clear();
    _groupTimes.clear();
    _reads = {};
    _groupIds = {};
    _readsLoaded = false;
    _markerRequested.clear();
    _pollTimer?.cancel();
    _pollTimer = null;
    _sseSub?.cancel();
    _sseSub = null;
    _groupEvSub?.cancel();
    _groupEvSub = null;
    _groupCounts.clear();
    ChatStream.stop();
    _privateIds = {};
    _serverCounts.clear();
    _uid = null;
    counts.value = const {};
    total.value = 0;
  }

  /// تعليم الجروب كمقروء الآن
  static void markGroupRead(String gid) {
    final uid = _uid;
    if (uid == null) return;
    pmAuthHeaders()
        .then((headers) => http
            .post(Uri.parse('$chatApiBase/api/group/$gid/read'), headers: headers)
            .timeout(const Duration(seconds: 15)))
        .catchError((_) => http.Response('', 0));
  }

  /// يجلب قائمة دردشاتي الخاصة وعلامة "غير مقروء" من الخادم، ثم يحدّث العدّادات
  static Future<void> _loadPrivateList() async {
    final uid = _uid;
    if (uid == null) return;
    final list = await fetchServerChats();
    if (list == null || _uid != uid) return;
    final ids = <String>{};
    final marked = <String>{};
    for (final c in list) {
      final id = '${c['chatId']}';
      ids.add(id);
      if (c['marked'] == true) marked.add(id);
    }
    _marked = marked;
    _sync('c', ids);
  }

  static void _sync(String kind, Set<String> ids) {
    final uid = _uid;
    if (uid == null) return;
    if (kind == 'c') {
      _privateIds = ids;
      _serverCounts.removeWhere((k, _) => !ids.contains(k));
      _publish();
      _pollPrivate();
      return;
    }
    if (kind == 'g') {
      // الجروبات تُعدّ من الخادم، فلا اشتراك Firebase للرسائل
      _groupCounts.removeWhere((k, _) => !ids.contains(k));
      _pollGroups();
      return;
    }
    final prefix = '$kind:';
    for (final k
        in _msgSubs.keys.where((k) => k.startsWith(prefix)).toList()) {
      if (!ids.contains(k.substring(2))) {
        _msgSubs.remove(k)?.cancel();
        _privateTimes.remove(k);
        _groupTimes.remove(k);
      }
    }
    final db = FirebaseDatabase.instance;
    for (final id in ids) {
      final key = '$prefix$id';
      if (_msgSubs.containsKey(key)) continue;
      final ref = db.ref('chats/$id/messages');
      _msgSubs[key] = ref
          .orderByChild('time')
          .limitToLast(100)
          .onSaved
          .listen((e) => _onMessages(kind, key, e.snapshot.value, uid),
              // محادثة معلّقة (طلب مراسلة) ترفض القراءة: نسمح بإعادة الاشتراك لاحقاً
              onError: (_) => _msgSubs.remove(key)?.cancel());
    }
    _publish();
  }

  static void _onMessages(String kind, String key, Object? raw, String uid) {
    final cutoff = ServerClock.now() - kNoticeLifetime.inMilliseconds;
    if (kind == 'c') {
      final times = <int>[];
      if (raw is Map) {
        for (final v in raw.values) {
          if (v is! Map || v['sender'] == uid || v['seen'] == true) continue;
          final t = v['time'];
          if (t is int && t > cutoff) times.add(t);
        }
      }
      _privateTimes[key] = times;
    } else {
      final times = <int>[];
      if (raw is Map) {
        for (final v in raw.values) {
          if (v is! Map || v['sender'] == uid) continue;
          final t = v['time'];
          if (t is int && t > cutoff) times.add(t);
        }
      }
      _groupTimes[key] = times;
    }
    _publish();
  }

  /// يجلب عدد غير المقروءة لكل جروب من الخادم، منذ آخر قراءة أو منذ 71 ساعة أيهما أحدث
  static Future<void> _pollGroups() async {
    final uid = _uid;
    if (uid == null || _groupPolling) return;
    _groupPolling = true;
    try {
      final headers = await pmAuthHeaders();
      final floor = ServerClock.now() - kNoticeLifetime.inMilliseconds;
      for (final gid in _groupIds.toList()) {
        // الخادم يحترم وقت القراءة المحفوظ عنده، ونرسل حد الـ71 ساعة فقط
        final since = floor;
        try {
          final res = await http
              .get(Uri.parse('$chatApiBase/api/group/$gid/unread?since=$since'),
                  headers: headers)
              .timeout(const Duration(seconds: 15));
          if (res.statusCode == 200) {
            final body = jsonDecode(res.body) as Map<String, dynamic>;
            _groupCounts[gid] = (body['unread'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {}
      }
      _publish();
    } catch (_) {} finally {
      _groupPolling = false;
    }
  }

  /// يجلب عدد غير المقروءة لكل دردشة عادية من الخادم، والخادم يحترم وقت المسح والعلامة
  static Future<void> _pollPrivate() async {
    final uid = _uid;
    if (uid == null || _polling) return;
    _polling = true;
    try {
      final headers = await pmAuthHeaders();
      final since = ServerClock.now() - kNoticeLifetime.inMilliseconds;
      for (final id in _privateIds.toList()) {
        final other = id.split('_').firstWhere((p) => p != uid, orElse: () => '');
        if (other.isEmpty) continue;
        try {
          final res = await http
              .get(Uri.parse('$chatApiBase/api/chat/$other/unread?since=$since'), headers: headers)
              .timeout(const Duration(seconds: 15));
          if (res.statusCode == 200) {
            final body = jsonDecode(res.body) as Map<String, dynamic>;
            _serverCounts[id] = (body['unread'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {}
      }
      _publish();
    } catch (_) {} finally {
      _polling = false;
    }
  }

  static void _publish() {
    final out = <String, int>{};
    var sum = 0;
    // الدردشات العادية: العدد من الخادم
    _serverCounts.forEach((id, n) {
      if (n > 0) {
        out['c:$id'] = n;
        sum += n;
      }
    });
    // محادثة مُعلَّمة يدوياً بلا رسائل غير مقروءة تظهر بعداد 1
    for (final id in _marked) {
      final key = 'c:$id';
      if (out.containsKey(key)) continue;
      out[key] = 1;
      sum += 1;
    }
    _groupCounts.forEach((gid, n) {
      if (n > 0) {
        out['g:$gid'] = n;
        sum += n;
      }
    });
    counts.value = out;
    total.value = sum;
  }
}

/// شارة عدد الرسائل غير المقروءة بجانب اسم المستخدم أو الجروب
class UnreadBadge extends StatelessWidget {
  /// c:<chatId> أو g:<gid>
  final String id;

  const UnreadBadge({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, int>>(
      valueListenable: Unread.counts,
      builder: (context, map, _) {
        final n = map[id] ?? 0;
        if (n <= 0) return const SizedBox.shrink();
        return Container(
          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              unreadLabel(n),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// إشعار واحد: alert تنبيه (أصفر)، warning تحذير (أحمر)، info إشعار (أخضر)
class NoticeData {
  final String id;
  final String type;
  final String title;
  final String text;
  final int time;

  /// معرّف صاحب الحدث (لإشعار المتابعة: من تابعك)
  final String? fromUid;

  const NoticeData({
    required this.id,
    required this.type,
    this.title = '',
    required this.text,
    required this.time,
    this.fromUid,
  });

  /// إشعار متابعة جديدة (يظهر بصورة المتابِع وزر رد المتابعة)
  bool get isFollow => type == 'follow' && fromUid != null;

  Color get color => noticeColor(type);
  String get label => noticeLabel(type);
  IconData get icon => noticeIcon(type);
}

Color noticeColor(String type) {
  switch (type) {
    case 'alert':
      return const Color(0xFFFFC107);
    case 'warning':
      return const Color(0xFFE53935);
    case 'update':
      return const Color(0xFF1E88E5);
    default:
      return const Color(0xFF43A047);
  }
}

String noticeLabel(String type) {
  switch (type) {
    case 'alert':
      return 'تنبيه';
    case 'warning':
      return 'تحذير';
    case 'update':
      return 'تحديث الإصدار';
    default:
      return 'إشعار';
  }
}

IconData noticeIcon(String type) {
  switch (type) {
    case 'alert':
      return Icons.error_outline;
    case 'warning':
      return Icons.warning_amber_rounded;
    case 'update':
      return Icons.system_update_outlined;
    default:
      return Icons.notifications_none;
  }
}

/// نص «منذ ...» لوقت بالملّي ثانية
String timeAgo(int ms) {
  final diff = DateTime.now().millisecondsSinceEpoch - ms;
  final mins = diff ~/ Duration.millisecondsPerMinute;
  if (mins < 1) return 'الآن';
  if (mins < 60) return 'منذ $mins د';
  final hours = mins ~/ 60;
  if (hours < 24) return 'منذ $hours س';
  return 'منذ ${hours ~/ 24} يوم';
}

/// إشعارات المستخدم: العامة للجميع + الموجّهة له، مع عدد غير المقروء
class Notices {
  Notices._();

  static final ValueNotifier<int> unread = ValueNotifier<int>(0);
  static final ValueNotifier<List<NoticeData>> items =
      ValueNotifier<List<NoticeData>>(const []);

  static String? _uid;
  static StreamSubscription<DatabaseEvent>? _allSub;
  static StreamSubscription<DatabaseEvent>? _mineSub;
  static StreamSubscription<DatabaseEvent>? _readsSub;
  static StreamSubscription<DatabaseEvent>? _followSub;
  static Timer? _tick;
  static List<NoticeData> _all = [];
  static List<NoticeData> _mine = [];
  static List<NoticeData> _follows = [];
  static Set<String> _reads = {};

  static void start(String uid) {
    if (_uid == uid) return;
    stop();
    _uid = uid;
    ServerClock.start();
    final db = FirebaseDatabase.instance;

    _allSub = db.ref('notifications_all').limitToLast(100).onSaved.listen((e) {
      _all = _parse(e.snapshot.value);
      // حذف الإشعارات العامة المنتهية (تسمح القواعد لأي مستخدم بحذف المنتهي فقط)
      final cutoff = _cutoff();
      for (final n in _all.where((n) => n.time <= cutoff)) {
        db.ref('notifications_all/${n.id}').remove().catchError((_) {});
      }
      _rebuild();
    }, onError: (_) {});

    _mineSub = db.ref('user_notifications/$uid').onSaved.listen((e) {
      _mine = _parse(e.snapshot.value);
      // حذف إشعاراتي المنتهية (أقدم من 3 أيام)
      final cutoff = _cutoff();
      for (final n in _mine.where((n) => n.time <= cutoff)) {
        db.ref('user_notifications/$uid/${n.id}').remove().catchError((_) {});
      }
      _rebuild();
    }, onError: (_) {});

    _readsSub = db.ref('notif_reads/$uid').onSaved.listen((e) {
      final raw = e.snapshot.value;
      _reads = raw is Map ? raw.keys.map((k) => '$k').toSet() : <String>{};
      _rebuild();
    }, onError: (_) {});

    // من تابعني: follow_notifs/<أنا>/<المتابِع> = {time}
    _followSub = db.ref('follow_notifs/$uid').onSaved.listen((e) {
      final raw = e.snapshot.value;
      final out = <NoticeData>[];
      final cutoff = _cutoff();
      if (raw is Map) {
        for (final en in raw.entries) {
          final v = en.value;
          final t = v is Map ? v['time'] : null;
          if (t is! int) continue;
          if (t <= cutoff) {
            // المنتهي: أنا صاحب العقدة فأحذفه
            db.ref('follow_notifs/$uid/${en.key}').remove().catchError((_) {});
            continue;
          }
          out.add(NoticeData(
            id: 'f_${en.key}_$t',
            type: 'follow',
            text: '',
            time: t,
            fromUid: '${en.key}',
          ));
        }
      }
      _follows = out;
      _rebuild();
    }, onError: (_) {});

    // إخفاء المنتهي أثناء بقاء التطبيق مفتوحاً
    _tick = Timer.periodic(const Duration(minutes: 5), (_) => _rebuild());
  }

  static void stop() {
    _allSub?.cancel();
    _mineSub?.cancel();
    _readsSub?.cancel();
    _followSub?.cancel();
    _allSub = _mineSub = _readsSub = _followSub = null;
    _tick?.cancel();
    _tick = null;
    _all = [];
    _mine = [];
    _follows = [];
    _reads = {};
    _uid = null;
    items.value = const [];
    unread.value = 0;
  }

  static int _cutoff() => ServerClock.now() - kNoticeLifetime.inMilliseconds;

  static List<NoticeData> _parse(Object? raw) {
    if (raw is! Map) return [];
    final now = DateTime.now().millisecondsSinceEpoch;
    final out = <NoticeData>[];
    for (final e in raw.entries) {
      final v = e.value;
      if (v is! Map) continue;
      final t = v['time'];
      out.add(NoticeData(
        id: '${e.key}',
        type: '${v['type'] ?? 'info'}',
        title: '${v['title'] ?? ''}',
        text: '${v['text'] ?? ''}',
        time: t is int ? t : now,
      ));
    }
    return out;
  }

  static void _rebuild() {
    final cutoff = _cutoff();
    final merged = [..._all, ..._mine, ..._follows]
        .where((n) => n.time > cutoff)
        .toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    items.value = merged;
    unread.value = merged.where((n) => !_reads.contains(n.id)).length;
  }

  static bool isUnread(String id) => !_reads.contains(id);

  /// تعليم كل الإشعارات الظاهرة كمقروءة
  static Future<void> markAllRead() =>
      markRead(items.value.map((n) => n.id));

  /// تعليم إشعارات محددة كمقروءة
  static Future<void> markRead(Iterable<String> wanted) async {
    final uid = _uid;
    if (uid == null) return;
    final ids = wanted.where((id) => !_reads.contains(id)).toList();
    if (ids.isEmpty) return;
    try {
      await FirebaseDatabase.instance
          .ref('notif_reads/$uid')
          .update({for (final id in ids) id: true});
    } catch (_) {}
  }
}
