import 'package:flutter/material.dart';

import '../mivo/mivo_firebase.dart';
import '../mivo/mivo_privacy.dart';
import '../screens/motion.dart';
import '../screens/system_gate.dart';
import 'mivo_edit_profile_screen.dart';

/// إعدادات ميفو: مستقلة تماماً عن إعدادات الدردشة.
/// الأقسام مبدئية وتنتظر تحديد البنود.
class MifoSettingsScreen extends StatelessWidget {
  const MifoSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text(
            'الإعدادات',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _SectionTitle('خصوصية'),
            const _PrivacySwitches(),
            const SizedBox(height: 24),
            const _SectionTitle('الواجهة'),
            const _SettingRow(icon: Icons.palette_outlined, title: 'قريباً'),
            const SizedBox(height: 24),
            const _SectionTitle('الحساب'),
            _SettingRow(
              icon: Icons.manage_accounts_outlined,
              title: 'تعديل الحساب',
              onTap: () => Navigator.of(context)
                  .push(sharedAxisRoute(const MivoEditProfileScreen())),
            ),
            _SettingRow(
              icon: Icons.logout_rounded,
              title: 'تسجيل الخروج من ميفو',
              onTap: () => _logout(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج'),
          content: const Text('هل تريد تسجيل الخروج من حساب ميفو؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await switchSystem(null);
    await MivoAuth.signOut();
  }
}

/// مفتاحا إظهار قائمتي المتابِعين و«يتابع» للآخرين.
class _PrivacySwitches extends StatefulWidget {
  const _PrivacySwitches();

  @override
  State<_PrivacySwitches> createState() => _PrivacySwitchesState();
}

class _PrivacySwitchesState extends State<_PrivacySwitches> {
  late final Stream<MivoPrivacy> _privacy =
      MivoPrivacy.watch(MivoFirebase.currentUid ?? '');

  Future<void> _set(String field, bool show) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await MivoPrivacy.set(field, !show);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذر حفظ الخصوصية')),
      );
    }
  }

  Widget _row(IconData icon, String title, String field, bool? hidden,
      Object? error) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          secondary: Icon(icon, color: Colors.white),
          title: Text(title, style: const TextStyle(color: Colors.white)),
          subtitle: Text(
            hidden == null
                ? (error == null ? 'جارٍ التحميل…' : 'تعذر التحميل: $error')
                : (hidden ? 'مخفية عن الآخرين' : 'ظاهرة للجميع'),
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          activeColor: Colors.black,
          activeTrackColor: Colors.white,
          value: !(hidden ?? false),
          onChanged: hidden == null ? null : (v) => _set(field, v),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MivoPrivacy>(
      stream: _privacy,
      builder: (context, snap) {
        final p = snap.data;
        return Column(
          children: [
            _row(Icons.group_outlined, 'إظهار المتابِعين', 'hideFollowers',
                p?.hideFollowers, snap.error),
            _row(Icons.person_add_alt_outlined, 'إظهار قائمة «يتابع»',
                'hideFollowing', p?.hideFollowing, snap.error),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white70,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.icon, required this.title, this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        leading: Icon(icon, color: Colors.white),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        onTap: onTap,
      ),
    );
  }
}
