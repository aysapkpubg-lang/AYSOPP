import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'package:flutter/services.dart';

import 'message_cleanup.dart';
import 'message_pins.dart';
import '../chat_api/chat_stream.dart';
import '../chat_api/saved_api.dart';

const Color _starColor = Color(0xFFFFC233);

/// مسار المحفوظات الشخصية للمستخدم. لا يقرأه ولا يكتبه غير صاحبه.
DatabaseReference savedRefFor(String uid) =>
    FirebaseDatabase.instance.ref('saved_messages/$uid');

/// يحفظ الرسالة بنجمة في المحفوظات الشخصية، أو يزيلها منها.
/// يُرجع رسالة خطأ عند الفشل، أو null عند النجاح.
Future<String?> setSavedMessage({
  required String uid,
  required Map<String, dynamic> message,
  required bool saved,
  required bool isGroup,
  required String srcId,
  required String srcName,
}) async {
  final id = message['id'] as String;
  try {
    final ref = savedRefFor(uid).child(id);
    if (!saved) {
      await ref.remove();
      return null;
    }
    await ref.set({
      'text': '${message['text'] ?? ''}',
      'sender': '${message['sender'] ?? ''}',
      'mt': message['time'] is int ? message['time'] : 0,
      'group': isGroup,
      'src': srcId,
      'srcName': srcName,
      'time': ServerValue.timestamp,
    });
    return null;
  } on FirebaseException catch (e) {
    // نُظهر رمز الخطأ الحقيقي ليسهل معرفة السبب (مثل permission-denied)
    return 'تعذّر حفظ الرسالة (${e.code})';
  } catch (e) {
    return 'تعذّر حفظ الرسالة ($e)';
  }
}

/// أيقونة النجمة الصغيرة التي تظهر على الرسالة المحفوظة
const Widget savedStarIcon = Icon(Icons.star_rounded, size: 12, color: _starColor);

/// شاشة الرسائل المحفوظة: قائمة بكل ما حفظه المستخدم بنجمة.
class SavedMessagesScreen extends StatefulWidget {
  const SavedMessagesScreen({super.key});

  @override
  State<SavedMessagesScreen> createState() => _SavedMessagesScreenState();
}

class _SavedMessagesScreenState extends State<SavedMessagesScreen> {
  final String _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  StreamSubscription<DatabaseEvent>? _sub;
  StreamSubscription<Map<String, dynamic>>? _srvSub;
  // محفوظات الجروب من Firebase، ومحفوظات الخاص من الخادم، تُدمجان في قائمة واحدة
  List<Map<String, dynamic>> _fbItems = [];
  List<Map<String, dynamic>> _srvItems = [];
  List<Map<String, dynamic>> _items = [];
  bool _loaded = false;

  void _mergeItems() {
    final out = [..._fbItems, ..._srvItems];
    int timeOf(Map<String, dynamic> m) =>
        m['time'] is int ? m['time'] as int : DateTime.now().millisecondsSinceEpoch;
    out.sort((a, b) => timeOf(b).compareTo(timeOf(a)));
    if (mounted) {
      setState(() {
        _items = out;
        _loaded = true;
      });
    }
  }

  Future<void> _loadServerSaved() async {
    _srvItems = await fetchMySavedPrivate();
    _mergeItems();
  }

  @override
  void initState() {
    super.initState();
    _loadServerSaved();
    _srvSub = ChatStream.savedEvents.listen((_) => _loadServerSaved());
    _sub = savedRefFor(_uid).onSaved.listen((e) {
      final v = e.snapshot.value;
      final out = <Map<String, dynamic>>[];
      if (v is Map) {
        v.forEach((key, val) {
          if (val is Map) {
            out.add({'id': key.toString(), ...Map<String, dynamic>.from(val)});
          }
        });
      }
      int timeOf(Map<String, dynamic> m) =>
          m['time'] is int ? m['time'] as int : DateTime.now().millisecondsSinceEpoch;
      out.sort((a, b) => timeOf(b).compareTo(timeOf(a)));
      _fbItems = out;
      _mergeItems();
    }, onError: (_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _srvSub?.cancel();
    super.dispose();
  }

  Future<void> _unsave(Map<String, dynamic> m) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (m['group'] == true) {
        await savedRefFor(_uid).child(m['id'] as String).remove();
      } else {
        await deleteSavedPrivate(m['id'] as String);
        await _loadServerSaved();
      }

    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر الإزالة')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: const Text('الرسائل المحفوظة',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_border_rounded, size: 56, color: muted),
                          const SizedBox(height: 12),
                          Text(
                            'لا توجد رسائل محفوظة بعد.\nاضغط مطولاً على أي رسالة ثم اختر "حفظ بنجمة".',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                        12, 12, 12, MediaQuery.of(context).padding.bottom + 16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final m = _items[i];
                      final text = pinPreview(m);
                      final src = '${m['srcName'] ?? ''}'.trim();
                      return Material(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                text,
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 15, height: 1.5),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      [
                                        if (src.isNotEmpty)
                                          (m['group'] == true ? 'جروب: $src' : 'من: $src'),
                                        if (m['mt'] is int && (m['mt'] as int) > 0)
                                          MessageCleanup.sentTime(m['mt'], null),
                                      ].where((s) => s.isNotEmpty).join(' · '),
                                      style: TextStyle(fontSize: 11, color: muted),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'نسخ',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.copy_rounded, size: 18),
                                    onPressed: () {
                                      Clipboard.setData(
                                          ClipboardData(text: '${m['text'] ?? ''}'));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('تم نسخ النص')));
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'إزالة من المحفوظات',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.star_rounded,
                                        size: 20, color: _starColor),
                                    onPressed: () => _unsave(m),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

/// يفتح شاشة الرسائل المحفوظة
void openSavedMessages(BuildContext context) {
  Navigator.of(context).push(
    sharedAxisRoute(const SavedMessagesScreen()),
  );
}
