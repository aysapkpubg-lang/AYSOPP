import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'account_manager.dart';
import 'motion.dart';
import 'achievements.dart';
import 'social_links.dart';
import 'bio_card.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';
import 'presence.dart';
import 'profile_widgets.dart';
import 'profile_visitors.dart';
import 'reports.dart';
import 'user_widgets.dart';
import 'last_system.dart';
import 'system_gate.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final String _uid = FirebaseAuth.instance.currentUser!.uid;

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  // توثيق البريد الإلكتروني (يختلف عن علامة التوثيق الزرقاء)
  bool _emailVerified = FirebaseAuth.instance.currentUser?.emailVerified ?? true;

  @override
  void initState() {
    super.initState();
    _refreshEmailStatus();
  }

  Future<void> _refreshEmailStatus() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      await u.reload();
      final fresh = FirebaseAuth.instance.currentUser;
      if (fresh != null && fresh.emailVerified) {
        // تحديث الصلاحيات التي تقرأها قواعد قاعدة البيانات
        await fresh.getIdToken(true);
      }
      if (mounted) setState(() => _emailVerified = fresh?.emailVerified ?? true);
    } catch (_) {}
  }

  Future<void> _sendVerification() async {
    try {
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();
      _showMessage('أرسلنا رابط التوثيق إلى بريدك. افتحه ثم اضغط «تحققت»');
    } on FirebaseAuthException catch (e) {
      _showMessage('تعذر الإرسال: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage('تعذر الإرسال: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل أنت متأكد أنك تريد تسجيل الخروج؟'),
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
    );
    if (ok != true) return;
    await Presence.stop();
    // ينسى الجهاز هذا الحساب (الحسابات الأخرى المحفوظة تبقى كما هي)
    await AccountManager.forgetCurrentOnLogout();
    await switchSystem(null);
    await FirebaseAuth.instance.signOut();
  }

  void _open(Widget screen) {
    Navigator.of(context).push(sharedAxisRoute(screen));
  }

  // سطر في بطاقة الخيارات: أيقونة داخل مربع ملوّن ثم العنوان
  Widget _tile(IconData icon, Color color, String title, VoidCallback onTap) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: color, size: 21),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: Icon(
        Icons.arrow_forward_ios_rounded,
        size: 15,
        color: Theme.of(context).hintColor,
      ),
      onTap: onTap,
    );
  }

  Widget _card(Widget child) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(24),
        child: child,
      ),
    );
  }

  Widget _emailCard() {
    return _card(
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Icon(Icons.mark_email_unread_rounded,
                color: Colors.orange, size: 30),
            const SizedBox(height: 8),
            Text(
              'بريدك ${FirebaseAuth.instance.currentUser?.email} غير موثّق',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _sendVerification,
              child: const Text('إرسال رابط التوثيق'),
            ),
            TextButton(
              onPressed: _refreshEmailStatus,
              child: const Text('تحققت'),
            ),
          ],
        ),
      ),
    );
  }

  // الصفحة الجانبية: الإنجازات وما تحتها من بطاقات وخيارات
  Widget _sidePanel() {
    return Drawer(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              AchievementsCard(uid: _uid),
              const SizedBox(height: 16),
              if (!_emailVerified &&
                  FirebaseAuth.instance.currentUser?.email != null) ...[
                _emailCard(),
                const SizedBox(height: 16),
              ],
              _card(
                Column(
                  children: [
                    _tile(
                      Icons.visibility_rounded,
                      const Color(0xFF4D9BE6),
                      'زوار ملفي الشخصي',
                      () => _open(const ProfileVisitorsScreen()),
                    ),
                    _tile(
                      Icons.play_circle_rounded,
                      const Color(0xFFE04F7A),
                      'ميفو',
                      () => switchSystem(LastSystem.mevo),
                    ),
                    _tile(
                      Icons.tune_rounded,
                      const Color(0xFF7C6CF2),
                      'الإعدادات',
                      () => _open(const SettingsScreen()),
                    ),
                    _tile(
                      Icons.switch_account_rounded,
                      const Color(0xFF2F7FD1),
                      'تبديل الحساب',
                      () => showAccountSwitcher(context),
                    ),
                    _tile(
                      Icons.rate_review_rounded,
                      const Color(0xFF2EAD8F),
                      'إرسال ملاحظة',
                      () => _open(const FeedbackScreen()),
                    ),
                    _tile(
                      Icons.logout_rounded,
                      Colors.red,
                      'تسجيل الخروج',
                      _logout,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: _sidePanel(),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text(
          'حسابي',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'القائمة',
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            icon: const Icon(Icons.menu_rounded, color: Colors.white),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: UserLive(
          uid: _uid,
          builder: (context, user) => SingleChildScrollView(
            padding: EdgeInsets.only(bottom: media.padding.bottom + 32),
            child: Column(
              children: [
                ProfileHeader(
                  user: user,
                  topInset: media.padding.top + kToolbarHeight,
                  onEdit: () => _open(const EditProfileScreen()),
                  chips: [
                    if (user.verified)
                      const ProfileChip(
                        icon: Icons.verified_rounded,
                        text: 'حساب موثّق',
                        color: Color(0xFF4D9BE6),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                FollowStatsRow(uid: _uid),
                const SizedBox(height: 16),
                BioCard(uid: _uid, editable: true),
                SocialLinksCard(uid: _uid, editable: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
