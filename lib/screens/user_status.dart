import '../chat_api/presence_api.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

// حالات التواجد: مشغول، بعيد، مع رد تلقائي اختياري
// user_status/<uid> = { mode: 'busy' | 'away', enabled: bool, autoReply: string }

const String kStatusBusy = 'busy';
const String kStatusAway = 'away';
const int kAutoReplyMax = 200;

class UserStatus {
  final String mode;
  final bool enabled;
  final String autoReply;

  const UserStatus({
    required this.mode,
    required this.enabled,
    required this.autoReply,
  });

  static const UserStatus none =
      UserStatus(mode: kStatusBusy, enabled: false, autoReply: '');

  /// الحالة تظهر للآخرين فقط عندما تكون مفعّلة
  bool get active => enabled && (mode == kStatusBusy || mode == kStatusAway);

  String get label => mode == kStatusAway ? 'بعيد' : 'مشغول';

  factory UserStatus.fromMap(Object? v) {
    if (v is! Map) return none;
    final mode = v['mode'] == kStatusAway ? kStatusAway : kStatusBusy;
    return UserStatus(
      mode: mode,
      enabled: v['enabled'] == true,
      autoReply: (v['autoReply'] as String?) ?? '',
    );
  }
}

/// متابعة حالة مستخدم (تُعاد القيمة فوراً عند أي تغيير)
Stream<UserStatus> watchUserStatus(String uid) async* {
  // يُحدَّث كل 15 ثانية من الخادم
  while (true) {
    yield await fetchUserStatus(uid);
    await Future.delayed(const Duration(seconds: 15));
  }
}

/// قراءة الحالة مرة واحدة
Future<UserStatus> fetchUserStatus(String uid) async {
  final p = await fetchUserPresence(uid);
  if (p == null) return UserStatus.none;
  final st = '${p['status'] ?? 'normal'}';
  return UserStatus(
    mode: st == 'away' ? kStatusAway : kStatusBusy,
    enabled: st == 'busy' || st == 'away',
    autoReply: '${p['autoReply'] ?? ''}',
  );
}

/// حفظ حالتي
Future<void> saveMyStatus(UserStatus status) {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  postMyStatusToServer(
    status: status.enabled ? status.mode : 'normal',
    autoReply: status.autoReply.trim(),
  );
  return FirebaseDatabase.instance.ref('user_status/$uid').set({
    'mode': status.mode,
    'enabled': status.enabled,
    'autoReply': status.autoReply.trim(),
  });
}

/// شاشة إعداد حالتي: مشغول/بعيد، تفعيل وإيقاف، ورد تلقائي اختياري
class UserStatusScreen extends StatefulWidget {
  const UserStatusScreen({super.key});

  @override
  State<UserStatusScreen> createState() => _UserStatusScreenState();
}

class _UserStatusScreenState extends State<UserStatusScreen> {
  bool _loading = true;
  bool _saving = false;
  String _mode = kStatusBusy;
  bool _enabled = false;
  final _reply = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final s = UserStatus.fromMap(
          (await FirebaseDatabase.instance.ref('user_status/$uid').get()).value);
      if (!mounted) return;
      setState(() {
        _mode = s.mode;
        _enabled = s.enabled;
        _reply.text = s.autoReply;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await saveMyStatus(UserStatus(
        mode: _mode,
        enabled: _enabled,
        autoReply: _reply.text,
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ حالتك')));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ الحالة، حاول مرة أخرى')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('حالة التواجد')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: SwitchListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    title: const Text('تفعيل الحالة',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('يراها الآخرون عند مراسلتك'),
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ),
                const SizedBox(height: 16),
                Text('اختر الحالة',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                _modeTile(
                  kStatusBusy,
                  'مشغول',
                  'لست متاحاً للرد الآن',
                  Icons.do_not_disturb_on_rounded,
                  const Color(0xFFE53935),
                ),
                const SizedBox(height: 8),
                _modeTile(
                  kStatusAway,
                  'بعيد',
                  'غائب مؤقتاً عن التطبيق',
                  Icons.schedule_rounded,
                  const Color(0xFFFFB300),
                ),
                const SizedBox(height: 20),
                Text('الرد التلقائي (اختياري)',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                TextField(
                  controller: _reply,
                  maxLength: kAutoReplyMax,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'مثال: سأرد عليك لاحقاً، شكراً لتفهمك',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('حفظ'),
                ),
              ],
            ),
    );
  }

  Widget _modeTile(
      String value, String title, String subtitle, IconData icon, Color color) {
    final cs = Theme.of(context).colorScheme;
    final selected = _mode == value;
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _mode = value),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? color : cs.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? color : cs.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
