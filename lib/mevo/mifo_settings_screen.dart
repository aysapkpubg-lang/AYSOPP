import 'package:flutter/material.dart';

import '../mivo/mivo_firebase.dart';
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
            const _SettingRow(
                icon: Icons.lock_outline_rounded, title: 'قريباً'),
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
