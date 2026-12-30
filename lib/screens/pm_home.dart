import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'pm_chat.dart';
import 'pm_chat_screen.dart';
import 'settings_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

// ===================== الشاشة الرئيسية لوضع CHAT PM =====================
// قائمة محادثات CHAT PM فقط. لا تظهر فيها أي دردشة من وضع CHAT.

class PmHomeView extends StatelessWidget {
  const PmHomeView({super.key});

  Future<void> _startChat(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => const _UsernameDialog(),
    );
    if (name == null || name.isEmpty || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final me = pmMyUid();
    try {
      final snap = await FirebaseDatabase.instance.ref('usernames/$name').get();
      final uid = snap.value;
      if (uid is! String || uid.isEmpty) {
        messenger.showSnackBar(
            const SnackBar(content: Text('لم يتم العثور على هذا المستخدم')));
        return;
      }
      if (uid == me) {
        messenger.showSnackBar(
            const SnackBar(content: Text('لا يمكنك مراسلة نفسك')));
        return;
      }
      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PmChatScreen(otherUid: uid)),
      );
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('تعذر البحث، حاول مرة أخرى')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = pmMyUid();
    final hint = Theme.of(context).hintColor;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kPmBg,
        appBar: AppBar(
          backgroundColor: kPmPanel,
          foregroundColor: Colors.white,
          scrolledUnderElevation: 0,
          title: const Text('CHAT PM',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: PmChamferBox(
                    cut: 10,
                    color: kPmPanel,
                    border: kPmGold,
                    child: Center(
                      child: Icon(Icons.settings, color: kPmGold, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'محادثة جديدة',
          backgroundColor: kPmGold,
          foregroundColor: Colors.black,
          shape: const BeveledRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          onPressed: () => _startChat(context),
          child: const Icon(Icons.add_comment_rounded),
        ),
        body: Column(
          children: [
            // الصورة واسم المستخدم: مشتركان مع وضع CHAT
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: UserLive(
                uid: me,
                builder: (context, u) => Row(
                  children: [
                    UserAvatar(user: u, radius: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NameWithBadge(
                            name: u.shownName,
                            verified: u.verified, goldVerified: u.goldVerified,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.white),
                          ),
                          if (u.username.isNotEmpty)
                            UsernameText(
                              username: u.username,
                              style: TextStyle(
                                  fontSize: 12.5, color: hint),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(height: 1, color: kPmGold.withOpacity(0.3)),
            Expanded(child: _PmChatList(myUid: me)),
          ],
        ),
      ),
    );
  }
}

// ===================== قائمة محادثات CHAT PM =====================
class _PmChatList extends StatelessWidget {
  final String myUid;
  const _PmChatList({required this.myUid});

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return StreamBuilder<DatabaseEvent>(
      stream: pmUserChatsRef(myUid).onSaved,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'تعذر تحميل المحادثات، تحقق من قواعد قاعدة البيانات',
                textAlign: TextAlign.center,
                style: TextStyle(color: hint),
              ),
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final v = snap.data!.snapshot.value;
        final rows = <MapEntry<String, Map>>[];
        if (v is Map) {
          v.forEach((chatId, val) {
            if (val is Map && val['with'] is String) {
              rows.add(MapEntry('$chatId', val));
            }
          });
        }
        int timeOf(Map m) => m['updatedAt'] is int ? m['updatedAt'] as int : 0;
        rows.sort((a, b) => timeOf(b.value).compareTo(timeOf(a.value)));

        if (rows.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'لا توجد محادثات في CHAT PM بعد.\nاضغط الزر أسفل الشاشة لبدء محادثة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: hint, height: 1.6),
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) =>
              _PmChatRow(otherUid: '${rows[i].value['with']}'),
        );
      },
    );
  }
}

class _PmChatRow extends StatelessWidget {
  final String otherUid;
  const _PmChatRow({required this.otherUid});

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PmChatScreen(otherUid: otherUid)),
      ),
      child: PmChamferBox(
        cut: 12,
        color: kPmPanel,
        border: Colors.white12,
        padding: const EdgeInsets.all(12),
        child: UserLive(
          uid: otherUid,
          builder: (context, u) => Row(
            children: [
              PmChamferBox(
                cut: 7,
                color: kPmSteel,
                border: kPmGold,
                child: UserAvatar(user: u, radius: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameWithBadge(
                      name: u.shownName,
                      verified: u.verified, goldVerified: u.goldVerified,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                    if (u.username.isNotEmpty)
                      UsernameText(
                        username: u.username,
                        style: TextStyle(fontSize: 12, color: hint),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: kPmGold),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== نافذة إدخال اسم المستخدم =====================
class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: kPmPanel,
        shape: const BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        title: const Text('محادثة جديدة', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: _c,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'اكتب اسم المستخدم',
            hintStyle: TextStyle(color: Colors.white38),
            prefixText: '@',
            prefixStyle: TextStyle(color: kPmGold),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kPmGold,
              foregroundColor: Colors.black,
            ),
            onPressed: () =>
                Navigator.pop(context, _c.text.trim().replaceFirst('@', '')),
            child: const Text('ابدأ'),
          ),
        ],
      ),
    );
  }
}
