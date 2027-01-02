import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../chat_api/account_api.dart' show deleteAccountOnServer;
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'motion.dart';
import 'system_gate.dart';
import 'package:flutter/services.dart';
import 'app_settings.dart';
import 'chat_sounds.dart';
import 'follows.dart';
import 'presence.dart';
import 'profile_visitors.dart';
import 'saved_messages.dart';
import 'social_actions.dart';
import 'group_invites.dart';
import 'last_seen_exceptions_screen.dart';
import '../chat_api/blocks_api.dart';
import 'chat_text_size_screen.dart';
import 'bubble_settings_screen.dart';
import 'user_status.dart';
import 'name_color_screen.dart';
import 'account_banners.dart';
import 'frames_screen.dart';

// ===================== عناصر التصميم المشتركة =====================
const Color _kBlue = Color(0xFF4D9BE6);
const Color _kPurple = Color(0xFF7C6CF2);
const Color _kGreen = Color(0xFF2EAD8F);
const Color _kOrange = Color(0xFFE8943A);
const Color _kGrey = Color(0xFF7A8A9E);
const Color _kRed = Color(0xFFE5484D);

// لون البطاقات، يتأقلم مع الوضع الداكن والفاتح
Color _cardColor(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.07), scheme.surface);
}

Color _mutedColor(BuildContext context) =>
    Theme.of(context).colorScheme.onSurfaceVariant;

// هيكل موحّد لكل شاشات الإعدادات (من اليمين لليسار)
class _Page extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Page({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(context).padding.bottom + 32),
          children: children,
        ),
      ),
    );
  }
}

// بطاقة تجمع عدة عناصر، ولها عنوان وملاحظة اختياريان
class _Section extends StatelessWidget {
  final String? title;
  final String? footer;
  final List<Widget> children;
  const _Section({this.title, this.footer, required this.children});

  @override
  Widget build(BuildContext context) {
    final muted = _mutedColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(title!,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: muted)),
            ),
          Material(
            color: _cardColor(context),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: muted.withValues(alpha: 0.15)),
                  children[i],
                ],
              ],
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(footer!,
                  style: TextStyle(fontSize: 12, height: 1.6, color: muted)),
            ),
        ],
      ),
    );
  }
}

// أيقونة داخل مربع ملوّن
class _IconBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconBox(this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

// صف ينقل إلى شاشة أو ينفّذ إجراء
class _NavRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Color? titleColor;
  final VoidCallback? onTap;
  const _NavRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.titleColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: onTap != null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: _IconBox(icon, color),
      title: Text(title,
          style: TextStyle(fontWeight: FontWeight.w700, color: titleColor)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: onTap == null
          ? null
          : Icon(Icons.arrow_forward_ios_rounded,
              size: 16, color: _mutedColor(context)),
      onTap: onTap,
    );
  }
}

// صف بمفتاح تشغيل/إيقاف
class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      secondary: _IconBox(icon, color),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: const TextStyle(fontSize: 12)),
      value: value,
      onChanged: onChanged,
    );
  }
}

// رأس بأيقونة كبيرة وعنوان ووصف
class _Hero extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  const _Hero({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      child: Column(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 42, color: color),
          ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.6, color: _mutedColor(context))),
        ],
      ),
    );
  }
}

ButtonStyle _bigButton([Color? color]) => FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    );

// ===================== شاشة الإعدادات الرئيسية =====================
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(sharedAxisRoute(page));
  }

  Future<void> _resetPassword(BuildContext context, String email) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      messenger.showSnackBar(const SnackBar(
        content: Text('تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك'),
      ));
    } on FirebaseAuthException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('تعذر الإرسال: ${e.message ?? e.code}'),
      ));
    }
  }

  Widget _accountCard(String? email) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1E5A99), Color(0xFF4B47A8)],
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white.withValues(alpha: 0.18),
            child: const Icon(Icons.person_rounded,
                color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('حسابي',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  email ?? 'البريد غير متوفر',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email;

    ChatSounds.load(); // قراءة إعداد الأصوات المحفوظ
    return _Page(
      title: 'الإعدادات',
      children: [
        _accountCard(email),
        _Section(
          title: 'الخطط المدفوعة',
          footer: 'المظاهر هنا تتغير حسب باقتك، وتظهر المتاحة لك فقط.',
          children: [
            _NavRow(
              icon: Icons.palette_outlined,
              color: _kPurple,
              title: 'فقاعات دردشة',
              subtitle: 'اختر مظهر فقاعات محادثاتك',
              onTap: () => _open(context, const BubbleSettingsScreen()),
            ),
            _NavRow(
              icon: Icons.format_color_text_rounded,
              color: const Color(0xFFFFB300),
              title: 'لون الاسم',
              subtitle: 'لون اسمك يظهر للآخرين بعد أن يمنحك المشرف إياه',
              onTap: () => _open(context, const NameColorScreen()),
            ),
            _NavRow(
              icon: Icons.crop_square_rounded,
              color: _kGreen,
              title: 'إطارات الصورة',
              subtitle: 'اختر إطار صورة حسابك',
              onTap: () => _open(context, const FramesScreen()),
            ),
            _NavRow(
              icon: Icons.panorama_rounded,
              color: _kGreen,
              title: 'بانر الحساب',
              subtitle: 'اختر بانر صفحتك الشخصية',
              onTap: () => _open(context, const AccountBannersScreen()),
            ),
          ],
        ),
        _Section(
          title: 'المحفوظات',
          children: [
            _NavRow(
              icon: Icons.star_rounded,
              color: _kOrange,
              title: 'الرسائل المحفوظة',
              subtitle: 'الرسائل التي حفظتها بنجمة',
              onTap: () => _open(context, const SavedMessagesScreen()),
            ),
          ],
        ),
        _Section(
          title: 'الحساب والأمان',
          children: [
            _NavRow(
              icon: Icons.lock_reset_rounded,
              color: _kBlue,
              title: 'إعادة تعيين كلمة السر',
              subtitle: 'نرسل رابطاً إلى بريدك الإلكتروني',
              onTap: email == null
                  ? null
                  : () => _resetPassword(context, email),
            ),
          ],
        ),
        _Section(
          title: 'المظهر',
          children: [
            if (AppSettings.chatPmEnabled)
              ValueListenableBuilder<String>(
              valueListenable: AppSettings.chatMode,
              builder: (_, mode, __) => _SwitchRow(
                icon: Icons.forum_rounded,
                color: _kPurple,
                title: 'CHAT PM',
                subtitle: 'الوضع الحالي: ${mode == 'chat_pm' ? 'CHAT PM' : 'CHAT'}',
                value: mode == 'chat_pm',
                onChanged: (on) =>
                    AppSettings.set('chat_mode', on ? 'chat_pm' : 'chat'),
              ),
            ),
            _NavRow(
              icon: Icons.text_fields_rounded,
              color: _kBlue,
              title: 'حجم الخط',
              subtitle: 'في المحادثات والرسائل، مع معاينة مباشرة',
              onTap: () => _open(context, const ChatTextSizeScreen()),
            ),
          ],
        ),
        _Section(
          title: 'الأصوات',
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: ChatSounds.enabled,
              builder: (_, on, __) => _SwitchRow(
                icon: on ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                color: _kBlue,
                title: 'أصوات المحادثات',
                subtitle: 'صوت خفيف عند إرسال الرسائل واستلامها',
                value: on,
                onChanged: ChatSounds.setEnabled,
              ),
            ),
          ],
        ),
        _Section(
          title: 'الإشعارات والخصوصية',
          children: [
            _NavRow(
              icon: Icons.visibility_rounded,
              color: _kBlue,
              title: 'خصوصية زيارات الملف',
              subtitle: 'تشغيل سجل الزيارات أو إيقافه',
              onTap: () => _open(context, const ProfileVisitorsScreen()),
            ),
            const _NavRow(
              icon: Icons.notifications_rounded,
              color: _kOrange,
              title: 'الإشعارات',
              subtitle: 'قريباً',
            ),
            _NavRow(
              icon: Icons.lock_rounded,
              color: _kGreen,
              title: 'الخصوصية',
              subtitle: 'حالة الاتصال وقوائم المتابعة',
              onTap: () => _open(context, const PrivacyScreen()),
            ),
            _NavRow(
              icon: Icons.bedtime_rounded,
              color: _kPurple,
              title: 'حالة التواجد',
              subtitle: 'مشغول أو بعيد مع رد تلقائي اختياري',
              onTap: () => _open(context, const UserStatusScreen()),
            ),
            _NavRow(
              icon: Icons.block_rounded,
              color: _kGrey,
              title: 'المستخدمون المحظورون',
              subtitle: 'إدارة قائمة الحظر',
              onTap: () => _open(context, const BlockedUsersScreen()),
            ),
          ],
        ),
        _Section(
          title: 'المظهر والبيانات',
          children: [
            _NavRow(
              icon: Icons.palette_rounded,
              color: _kPurple,
              title: 'المظهر',
              subtitle: 'الوضع الداكن أو الفاتح',
              onTap: () => _open(context, const AppearanceScreen()),
            ),
            _NavRow(
              icon: Icons.storage_rounded,
              color: _kBlue,
              title: 'التخزين والبيانات',
              subtitle: 'مسح الصور المؤقتة',
              onTap: () => _open(context, const StorageScreen()),
            ),
          ],
        ),
        _Section(
          title: 'حول',
          children: [
            _NavRow(
              icon: Icons.info_rounded,
              color: _kBlue,
              title: 'عن التطبيق',
              subtitle: 'اسم التطبيق ورقم الإصدار',
              onTap: () => _open(context, const AboutScreen()),
            ),
            _NavRow(
              icon: Icons.privacy_tip_rounded,
              color: _kGreen,
              title: 'سياسة الخصوصية',
              subtitle: 'كيف نتعامل مع بياناتك',
              onTap: () => _open(
                  context,
                  const PolicyScreen(
                    title: 'سياسة الخصوصية',
                    text: kPrivacyPolicyText,
                  )),
            ),
            _NavRow(
              icon: Icons.description_rounded,
              color: _kGrey,
              title: 'شروط الاستخدام',
              subtitle: 'قواعد استخدام التطبيق',
              onTap: () => _open(
                  context,
                  const PolicyScreen(
                    title: 'شروط الاستخدام',
                    text: kTermsText,
                  )),
            ),
          ],
        ),
        _Section(
          title: 'منطقة الخطر',
          children: [
            _NavRow(
              icon: Icons.delete_forever_rounded,
              color: _kRed,
              titleColor: _kRed,
              title: 'حذف الحساب',
              subtitle: 'إجراء نهائي لا يمكن التراجع عنه',
              onTap: () => _open(context, const DeleteAccountScreen()),
            ),
          ],
        ),
      ],
    );
  }
}

// ===================== الإشعارات =====================
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Future<void> _set(String key, bool v) async {
    await AppSettings.set(key, v);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'الإشعارات',
      children: [
        _Section(
          children: [
            _SwitchRow(
              icon: Icons.chat_bubble_rounded,
              color: _kBlue,
              title: 'رسائل الدردشة الخاصة',
              value: AppSettings.flag('notify_messages'),
              onChanged: (v) => _set('notify_messages', v),
            ),
            _SwitchRow(
              icon: Icons.groups_rounded,
              color: _kGreen,
              title: 'رسائل الجروبات',
              value: AppSettings.flag('notify_groups'),
              onChanged: (v) => _set('notify_groups', v),
            ),
            _SwitchRow(
              icon: Icons.campaign_rounded,
              color: _kOrange,
              title: 'الإشعارات والتنبيهات من الإدارة',
              value: AppSettings.flag('notify_notices'),
              onChanged: (v) => _set('notify_notices', v),
            ),
          ],
        ),
      ],
    );
  }
}

// ===================== الخصوصية =====================
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  Future<void> _set(String key, bool v) async {
    await AppSettings.set(key, v);
    // إخفاء آخر ظهور يُطبَّق على الخادم أيضاً، لأن القواعد هي التي تمنع القراءة
    if (key == 'hide_last_seen') {
      await FirebaseDatabase.instance
          .ref('last_seen_privacy/${currentUid()}')
          .set(v ? 'nobody' : 'everyone');
    }
    // نعيد تطبيق الخصوصية فوراً على حالة الاتصال
    await Presence.reapply();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'الخصوصية',
      children: [
        _Section(
          title: 'حالة النشاط',
          children: [
            _SwitchRow(
              icon: Icons.visibility_off_rounded,
              color: _kGreen,
              title: 'إخفاء حالة الاتصال',
              subtitle: 'لن يرى الآخرون أنك متصل الآن',
              value: AppSettings.flag('hide_online'),
              onChanged: (v) => _set('hide_online', v),
            ),
            _SwitchRow(
              icon: Icons.schedule_rounded,
              color: _kOrange,
              title: 'إخفاء آخر ظهور',
              subtitle: 'لن يظهر وقت آخر دخول لك',
              value: AppSettings.flag('hide_last_seen'),
              onChanged: (v) => _set('hide_last_seen', v),
            ),
            ListTile(
              leading: const Icon(Icons.people_alt_rounded),
              title: const Text('استثناءات آخر ظهور'),
              subtitle: const Text('أشخاص محددون يرون آخر ظهورك رغم إخفائه'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LastSeenExceptionsScreen(),
                ),
              ),
            ),
          ],
        ),
        // الجروبات: من يستطيع إضافتي إليها
        const _Section(
          title: 'الجروبات',
          children: [AddPrivacyTile()],
        ),
        // خصوصية المتابعة: تُحفظ في قاعدة البيانات ليراها الآخرون
        StreamBuilder<DatabaseEvent>(
          stream: FirebaseDatabase.instance
              .ref('follow_privacy/${currentUid()}')
              .onSaved,
          builder: (context, snap) {
            final v = snap.data?.snapshot.value;
            final showFollowers = !(v is Map && v['followers'] == false);
            final showFollowing = !(v is Map && v['following'] == false);
            return _Section(
              title: 'المتابعة',
              footer:
                  'إذا تابعتَ شخصاً وتابعك أيضاً فأنتما صديقان. قائمة الأصدقاء تتبع هذين الإعدادين.',
              children: [
                _SwitchRow(
                  icon: Icons.group_rounded,
                  color: _kBlue,
                  title: 'إظهار المتابعين',
                  subtitle:
                      'عند الإيقاف لا يرى الآخرون عدد متابعيك ولا قائمتهم',
                  value: showFollowers,
                  onChanged: (x) => setFollowPrivacy('followers', x),
                ),
                _SwitchRow(
                  icon: Icons.person_add_alt_1_rounded,
                  color: _kPurple,
                  title: 'إظهار من أتابعهم',
                  subtitle: 'عند الإيقاف لا يرى الآخرون من تتابعهم',
                  value: showFollowing,
                  onChanged: (x) => setFollowPrivacy('following', x),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ===================== المستخدمون المحظورون =====================
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  bool _loading = true;
  List<MapEntry<String, Map<dynamic, dynamic>>> _users = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = FirebaseDatabase.instance;
    final me = currentUid();
    final list = <MapEntry<String, Map<dynamic, dynamic>>>[];
    try {
      for (final row in await fetchMyBlocks()) {
        list.add(MapEntry(
          '${row['uid']}',
          {'name': row['display_name'], 'username': row['username']},
        ));
      }
    } catch (_) {
      // نعرض القائمة الفارغة عند الفشل
    }
    if (mounted) {
      setState(() {
        _users = list;
        _loading = false;
      });
    }
  }

  Future<void> _unblock(String uid) async {
    await setBlocked(uid, false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'المستخدمون المحظورون',
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 80),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_users.isEmpty)
          const _Hero(
            icon: Icons.verified_user_rounded,
            color: _kGreen,
            title: 'لا يوجد مستخدمون محظورون',
            text: 'من تحظره سيظهر هنا، ويمكنك إلغاء حظره في أي وقت.',
          )
        else
          _Section(
            title: 'قائمة الحظر (${_users.length})',
            children: [
              for (final e in _users)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text('${e.value['name'] ?? 'مستخدم'}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '@${e.value['username'] ?? ''}',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                  ),
                  trailing: OutlinedButton(
                    onPressed: () => _unblock(e.key),
                    child: const Text('إلغاء الحظر'),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

// ===================== المظهر =====================
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  Future<void> _choose(bool dark) async {
    await AppSettings.set('theme', dark ? 'dark' : 'light');
    if (mounted) setState(() {});
  }

  // بطاقة معاينة مصغّرة للمظهر
  Widget _option({required bool dark, required String label}) {
    final selected = AppSettings.darkMode.value == dark;
    final primary = Theme.of(context).colorScheme.primary;
    final background = dark ? const Color(0xFF071C33) : const Color(0xFFF4F7FB);
    final line = dark ? Colors.white24 : Colors.black12;

    Widget bubble(Alignment alignment, Color color, double width) => Align(
          alignment: alignment,
          child: Container(
            width: width,
            height: 18,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(9),
            ),
          ),
        );

    return Expanded(
      child: Material(
        color: _cardColor(context),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _choose(dark),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: selected ? primary : Colors.transparent, width: 2),
            ),
            child: Column(
              children: [
                Container(
                  height: 130,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      bubble(Alignment.centerRight, line, 80),
                      bubble(
                          Alignment.centerLeft, const Color(0xFF1E5A99), 64),
                      bubble(Alignment.centerRight, line, 52),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      size: 20,
                      color: selected ? primary : _mutedColor(context),
                    ),
                    const SizedBox(width: 6),
                    Text(label,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'المظهر',
      children: [
        Row(
          children: [
            _option(dark: true, label: 'داكن'),
            const SizedBox(width: 12),
            _option(dark: false, label: 'فاتح'),
          ],
        ),
      ],
    );
  }
}

// ===================== التخزين =====================
class StorageScreen extends StatelessWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'التخزين والبيانات',
      children: [
        const _Hero(
          icon: Icons.cleaning_services_rounded,
          color: _kBlue,
          title: 'الصور المؤقتة',
          text: 'امسح الصور المحمّلة مؤقتاً في الذاكرة.',
        ),
        FilledButton.icon(
          style: _bigButton(),
          icon: const Icon(Icons.cleaning_services_outlined),
          label: const Text('مسح الصور المؤقتة'),
          onPressed: () {
            PaintingBinding.instance.imageCache
              ..clear()
              ..clearLiveImages();
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم مسح الصور المؤقتة')));
          },
        ),
      ],
    );
  }
}

// ===================== نصوص السياسة والشروط =====================
const String kPrivacyPolicyText =
    'سياسة الخصوصية\n\n'
    'نحن في AYSOPP نحترم خصوصيتك. نجمع البريد الإلكتروني واسم المستخدم '
    'والبيانات التي تضيفها بنفسك، ونستخدمها لتشغيل التطبيق فقط.\n\n'
    'لا نبيع بياناتك ولا نشاركها مع أطراف خارجية إلا عند الضرورة القانونية.\n\n'
    'يمكنك التحكم في الإشعارات وحالة الاتصال من صفحة الإعدادات، ويمكنك حذف حسابك '
    'في أي وقت.\n\n'
    'ملاحظة: هذا نص مبدئي ويجب مراجعته قانونياً قبل النشر.';

const String kTermsText =
    'شروط الاستخدام\n\n'
    'باستخدامك لتطبيق AYSOPP فإنك توافق على احترام الآخرين، وعدم نشر محتوى مسيء '
    'أو غير قانوني، وعدم انتحال شخصية الآخرين.\n\n'
    'يحق للإدارة حذف المحتوى المخالف أو تعليق الحسابات المخالفة.\n\n'
    'ملاحظة: هذا نص مبدئي ويجب مراجعته قانونياً قبل النشر.';

// ===================== عرض النصوص =====================
class PolicyScreen extends StatelessWidget {
  final String title;
  final String text;
  const PolicyScreen({super.key, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: title,
      children: [
        _Section(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: Text(text, style: const TextStyle(height: 1.8)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ===================== عن التطبيق =====================
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  // رقم الإصدار يُقرأ من التطبيق نفسه، فيتغير تلقائياً مع كل تحديث
  static const _channel = MethodChannel('aysopp/app_version');
  late final Future<Map<dynamic, dynamic>?> _info =
      _channel.invokeMapMethod<dynamic, dynamic>('get');

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'عن التطبيق',
      children: [
        FutureBuilder<Map<dynamic, dynamic>?>(
          future: _info,
          builder: (context, snap) {
            final m = snap.data;
            final version = m == null ? '...' : '${m['version']}';
            return _Hero(
              icon: Icons.chat_bubble_rounded,
              color: _kBlue,
              title: 'AYSOPP',
              text: 'الإصدار $version',
            );
          },
        ),
      ],
    );
  }
}

// ===================== حذف الحساب =====================
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  bool _busy = false;

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف الحساب'),
          content: const Text(
              'سيتم حذف حسابك نهائياً ولا يمكن التراجع عن ذلك. هل أنت متأكد؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف نهائي'),
            ),
          ],
        ),
      ),
    );
    if (sure != true || !mounted) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final uid = user.uid;
      final db = FirebaseDatabase.instance;

      // 0) الخادم أولاً: بيانات الحساب في Postgres، فإن فشل لا تُحذف بقية البيانات
      if (!await deleteAccountOnServer()) throw Exception('تعذّر حذف الحساب من الخادم');

      // 1) نقرأ الاسم قبل حذف الملف الشخصي لتحرير حجزه
      final userSnap = await db.ref('users/$uid').get();
      final username = (userSnap.value as Map?)?['username'] as String?;

      // 2) نحذف بيانات المستخدم دفعة واحدة (null يعني حذف)
      final updates = <String, Object?>{
        'users/$uid': null,
        'avatars/$uid': null,
        'user_pins/$uid': null,
        'user_chat_pins/$uid': null,
        'notif_reads/$uid': null,
        'blocks/$uid': null,
        'presence/$uid': null,
        'public_keys/$uid': null,
        'user_bubble_style/$uid': null,
        'user_chat_background/$uid': null,
        'user_banner/$uid': null,
        'follow_privacy/$uid': null,
        if (username != null && username.isNotEmpty)
          'usernames/$username': null,
      };

      // هذه العقد تُحذف عنصراً عنصراً، لأن قواعد الأمان تسمح بحذف كل عنصر
      for (final path in [
        'user_chats',
        'user_notifications',
        'user_groups',
        'group_reads',
        'followers',
        'following',
        'follow_notifs',
      ]) {
        final snap = await db.ref('$path/$uid').get();
        final v = snap.value;
        if (v is Map) {
          for (final key in v.keys) {
            updates['$path/$uid/$key'] = null;
            // المتابعة علاقة من الطرفين: نحذف الجهة المقابلة أيضاً
            if (path == 'following') {
              updates['followers/$key/$uid'] = null;
              updates['follow_notifs/$key/$uid'] = null;
            }
            if (path == 'followers') {
              updates['following/$key/$uid'] = null;
            }
            // عضوية الجروب تُحذف أيضاً حتى لا تبقى سجلات لمستخدم محذوف
            if (path == 'user_groups') {
              updates['group_members/$key/$uid'] = null;
            }
          }
        }
      }
      updates['user_chat_prefs/$uid'] = null;
      // سجل الزيارات يُحذف منفصلاً حتى لا يمنع حذف الحساب إن لم تُنشر قواعده بعد
      await db.ref('profile_visitors/$uid').remove().catchError((_) {});
      await db.ref('visit_privacy/$uid').remove().catchError((_) {});
      await db.ref('achievements/$uid').remove().catchError((_) {});
      await db.ref('social_links/$uid').remove().catchError((_) {});
      await db.ref().update(updates);

      // 3) نحذف حساب المصادقة في النهاية
      await user.delete();
      // بعد الحذف يعود التطبيق لشاشة اختيار النظام
      await switchSystem(null);
    } on FirebaseAuthException catch (e) {
      final msg = e.code == 'requires-recent-login'
          ? 'سجّل الخروج ثم الدخول من جديد، ثم حاول مرة أخرى'
          : 'تعذر حذف الحساب: ${e.message ?? e.code}';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر حذف الحساب: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'حذف الحساب',
      children: [
        const _Hero(
          icon: Icons.warning_amber_rounded,
          color: _kRed,
          title: 'حذف الحساب إجراء نهائي',
          text: 'سيتم فقدان حسابك ولن تستطيع استعادته.',
        ),
        _busy
            ? const Center(child: CircularProgressIndicator())
            : FilledButton(
                style: _bigButton(_kRed),
                onPressed: _delete,
                child: const Text('حذف حسابي'),
              ),
      ],
    );
  }
}
