import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'channels_screen.dart';
import 'unread.dart';
import 'chat_text_scale.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // بدء متابعة الرسائل غير المقروءة لحساب المستخدم
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      Unread.start(uid);
      Notices.start(uid);
      ChatTextScale.start(uid);
    }
  }

  @override
  void dispose() {
    Unread.stop();
    Notices.stop();
    ChatTextScale.stop();
    super.dispose();
  }

  Widget _tab(int i, Widget child) {
    final active = i == _index;
    return IgnorePointer(
      ignoring: !active,
      child: AnimatedOpacity(
        opacity: active ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        child: TickerMode(enabled: active, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // عكس الاتجاه (يمين ↔ يسار) للشاشة الرئيسية والحساب وشريط التنقل
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        // الشاشتان تبقيان محمّلتين مع تلاشٍ سلس عند التبديل
        body: Stack(
          children: [
            _tab(0, const HomeScreen()),
            _tab(1, const ChannelsScreen()),
            _tab(2, const ProfileScreen()),
          ],
        ),
        bottomNavigationBar: Builder(
          builder: (context) {
            // ألوان الشريط تتبع الوضع الداكن أو الفاتح
            final dark = Theme.of(context).brightness == Brightness.dark;
            final fg = dark ? Colors.white : const Color(0xFF071C33);
            return DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: dark
                        ? Colors.white.withOpacity(0.08)
                        : Colors.black.withOpacity(0.08),
                  ),
                ),
              ),
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 68,
                  elevation: 0,
                  backgroundColor:
                      dark ? const Color(0xFF071C33) : Colors.white,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor:
                      dark ? const Color(0xFF1E5A99) : const Color(0xFFD6E4F5),
                  indicatorShape: const StadiumBorder(),
                  iconTheme: WidgetStateProperty.all(IconThemeData(color: fg)),
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: states.contains(WidgetState.selected)
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                ),
                child: NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    NavigationDestination(
                      icon: ValueListenableBuilder<int>(
                        valueListenable: Unread.total,
                        builder: (context, n, _) => Badge(
                          isLabelVisible: n > 0,
                          label: Text(unreadLabel(n)),
                          child: const Icon(Icons.forum_outlined),
                        ),
                      ),
                      selectedIcon: ValueListenableBuilder<int>(
                        valueListenable: Unread.total,
                        builder: (context, n, _) => Badge(
                          isLabelVisible: n > 0,
                          label: Text(unreadLabel(n)),
                          child: const Icon(Icons.forum_rounded),
                        ),
                      ),
                      label: 'المحادثات',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.campaign_outlined),
                      selectedIcon: Icon(Icons.campaign_rounded),
                      label: 'القنوات',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.account_circle_outlined),
                      selectedIcon: Icon(Icons.account_circle_rounded),
                      label: 'حسابي',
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
