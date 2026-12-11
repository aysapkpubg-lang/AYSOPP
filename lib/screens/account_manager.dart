import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'presence.dart';
import 'share_intake.dart' show kAppNavigatorKey;
import 'social_auth.dart';
import 'user_widgets.dart';

const Color _kAccent = Color(0xFF2F7FD1);
const Color _kAccentDark = Color(0xFF1E5A99);

/// حساب محفوظ على هذا الجهاز (بيانات تعريفية فقط، وكلمة المرور تُحفظ مشفّرة على حدة)
class SavedAccount {
  final String uid;
  final String email;

  /// طريقة الدخول: password أو google
  final String method;
  final String name;
  final String username;

  const SavedAccount({
    required this.uid,
    this.email = '',
    this.method = 'password',
    this.name = '',
    this.username = '',
  });

  bool get isGoogle => method == 'google';
  String get title =>
      name.isNotEmpty ? name : (email.isNotEmpty ? email : 'حساب');
  String get subtitle => username.isNotEmpty ? '@$username' : email;

  SavedAccount copyWith({
    String? email,
    String? method,
    String? name,
    String? username,
  }) =>
      SavedAccount(
        uid: uid,
        email: email ?? this.email,
        method: method ?? this.method,
        name: name ?? this.name,
        username: username ?? this.username,
      );

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'method': method,
        'name': name,
        'username': username,
      };

  static SavedAccount? fromJson(Object? v) {
    if (v is! Map) return null;
    final uid = '${v['uid'] ?? ''}';
    if (uid.isEmpty) return null;
    return SavedAccount(
      uid: uid,
      email: '${v['email'] ?? ''}',
      method: v['method'] == 'google' ? 'google' : 'password',
      name: '${v['name'] ?? ''}',
      username: '${v['username'] ?? ''}',
    );
  }
}

/// إدارة تعدد الحسابات: حفظ الحسابات، التبديل بينها، وإضافة حساب جديد.
/// بيانات كل حساب (محادثات، إعدادات، مفاتيح التشفير) مرتبطة بمعرّفه uid،
/// فلا تختلط بين الحسابات.
class AccountManager {
  AccountManager._();

  static const int maxAccounts = 5;

  // تخزين مشفّر بمفتاح من Android Keystore
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  static const _listKey = 'saved_accounts_v1';
  static String _pwKey(String uid) => 'saved_account_pw_$uid';

  static final ValueNotifier<List<SavedAccount>> accounts =
      ValueNotifier<List<SavedAccount>>(const []);

  /// true أثناء التبديل: AuthGate يعرض شاشة انتقال بدل الشاشة الحالية
  static final ValueNotifier<bool> switching = ValueNotifier<bool>(false);
  static final ValueNotifier<String> switchingLabel = ValueNotifier<String>('');

  static bool _started = false;
  static Future<void> _queue = Future<void>.value();

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    // مستمع الدخول أولاً، حتى لا يتأخر بسبب قراءة التخزين المشفّر
    FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    try {
      final raw = await _storage
          .read(key: _listKey)
          .timeout(const Duration(seconds: 3));
      if (raw != null) {
        accounts.value = (jsonDecode(raw) as List)
            .map(SavedAccount.fromJson)
            .whereType<SavedAccount>()
            .toList();
      }
    } catch (_) {}
  }

  static void _persist() {
    _queue = _queue.then((_) async {
      try {
        await _storage.write(
          key: _listKey,
          value: jsonEncode(accounts.value.map((a) => a.toJson()).toList()),
        );
      } catch (_) {}
    });
  }

  static SavedAccount? byUid(String uid) {
    for (final a in accounts.value) {
      if (a.uid == uid) return a;
    }
    return null;
  }

  static String _methodOf(User user) {
    final ids = user.providerData.map((p) => p.providerId).toSet();
    if (ids.contains('password')) return 'password';
    if (ids.contains('google.com')) return 'google';
    return 'password';
  }

  static void _upsert(User user, {String? method}) {
    final list = [...accounts.value];
    final i = list.indexWhere((a) => a.uid == user.uid);
    final m = method ?? _methodOf(user);
    if (i >= 0) {
      list[i] = list[i].copyWith(email: user.email ?? list[i].email, method: m);
    } else {
      list.add(SavedAccount(uid: user.uid, email: user.email ?? '', method: m));
    }
    accounts.value = list;
    _persist();
  }

  static Future<void> _onAuth(User? user) async {
    if (user == null) return;
    _upsert(user);
    await _refreshProfile(user.uid);
  }

  // يحدّث الاسم واسم المستخدم المخزّنين لعرضهما في شاشة الدخول
  static Future<void> _refreshProfile(String uid) async {
    try {
      final v = (await FirebaseDatabase.instance.ref('users/$uid').get()).value;
      if (v is! Map) return;
      final name = '${v['name'] ?? ''}'.trim();
      final username = '${v['username'] ?? ''}'.trim();
      final list = [...accounts.value];
      final i = list.indexWhere((a) => a.uid == uid);
      if (i < 0) return;
      if (list[i].name == name && list[i].username == username) return;
      list[i] = list[i].copyWith(name: name, username: username);
      accounts.value = list;
      _persist();
    } catch (_) {}
  }

  static Future<void> refreshCurrent() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u != null) await _refreshProfile(u.uid);
  }

  /// يحفظ كلمة مرور حساب البريد مشفّرة على الجهاز ليتم التبديل إليه بسرعة
  static Future<void> rememberPassword(User user, String password) async {
    _upsert(user, method: 'password');
    try {
      await _storage.write(key: _pwKey(user.uid), value: password);
    } catch (_) {}
  }

  static Future<bool> hasPassword(String uid) async {
    try {
      final v = await _storage.read(key: _pwKey(uid));
      return v != null && v.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// إزالة حساب من هذا الجهاز (لا يحذف الحساب نفسه)
  static Future<void> remove(String uid) async {
    accounts.value = accounts.value.where((a) => a.uid != uid).toList();
    _persist();
    try {
      await _storage.delete(key: _pwKey(uid));
    } catch (_) {}
  }

  /// عند تسجيل الخروج: ينسى الجهاز هذا الحساب ويتوقف وصول إشعاراته إليه
  static Future<void> forgetCurrentOnLogout() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      await FirebaseDatabase.instance.ref('fcm_tokens/${u.uid}').remove();
    } catch (_) {}
    await remove(u.uid);
  }

  static void _toast(String message) {
    final ctx = kAppNavigatorKey.currentContext;
    if (ctx == null) return;
    ScaffoldMessenger.maybeOf(ctx)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  // يخرج من الحساب الحالي بهدوء دون نسيانه
  static Future<void> _leaveCurrent() async {
    kAppNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    try {
      await Presence.stop();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
    // مهلة قصيرة ليُغلق AuthGate شاشات الحساب السابق ويوقف مستمعاتها
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  // يدخل بحساب محفوظ. يعيد رسالة الخطأ أو null عند النجاح
  static Future<String?> _signIn(SavedAccount a) async {
    try {
      if (a.isGoogle) {
        final cred = await signInWithGoogle();
        return cred == null ? 'تم إلغاء تسجيل الدخول' : null;
      }
      String? pw;
      try {
        pw = await _storage.read(key: _pwKey(a.uid));
      } catch (_) {}
      if (pw == null || pw.isEmpty || a.email.isEmpty) {
        return 'سجّل الدخول لهذا الحساب من جديد ليُحفظ للتبديل السريع';
      }
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: a.email, password: pw);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
        case 'user-not-found':
          try {
            await _storage.delete(key: _pwKey(a.uid));
          } catch (_) {}
          return 'تغيّرت بيانات هذا الحساب، سجّل الدخول من جديد';
        case 'network-request-failed':
          return 'تحقق من اتصالك بالإنترنت ثم أعد المحاولة';
        case 'user-disabled':
          return 'هذا الحساب معطّل';
        default:
          return e.message ?? 'تعذر تسجيل الدخول';
      }
    } catch (e) {
      return 'تعذر تسجيل الدخول: $e';
    }
  }

  /// التبديل إلى حساب محفوظ
  static Future<void> switchTo(SavedAccount target) async {
    if (switching.value) return;
    final current = FirebaseAuth.instance.currentUser;
    if (current != null && current.uid == target.uid) return;
    final previous = current == null ? null : byUid(current.uid);

    switchingLabel.value = target.title;
    switching.value = true;
    String? error;
    try {
      await _leaveCurrent();
      error = await _signIn(target);
      // عند الفشل نعود للحساب السابق إن أمكن
      if (error != null && previous != null && !previous.isGoogle) {
        await _signIn(previous);
      }
    } catch (e) {
      error = 'تعذر التبديل: $e';
    } finally {
      switching.value = false;
    }
    if (error != null) _toast(error);
  }

  /// إضافة حساب: نخرج من الحالي دون نسيانه، فتظهر شاشة الدخول
  static Future<void> addAccount() async {
    if (switching.value) return;
    if (accounts.value.length >= maxAccounts) {
      _toast('يمكنك حفظ $maxAccounts حسابات كحد أقصى');
      return;
    }
    switchingLabel.value = '';
    switching.value = true;
    try {
      await _leaveCurrent();
    } catch (_) {
    } finally {
      switching.value = false;
    }
  }

  /// قبل مغادرة حساب بريد لم تُحفظ كلمة مروره بعد، نطلبها مرة واحدة لنتمكن من العودة إليه
  static Future<void> ensureRemembered(BuildContext context) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || (u.email ?? '').isEmpty) return;
    if (!u.providerData.any((p) => p.providerId == 'password')) return;
    if (await hasPassword(u.uid)) return;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _RememberPasswordDialog(user: u),
    );
  }
}

// ===================== نافذة حفظ كلمة المرور =====================

class _RememberPasswordDialog extends StatefulWidget {
  final User user;
  const _RememberPasswordDialog({required this.user});

  @override
  State<_RememberPasswordDialog> createState() =>
      _RememberPasswordDialogState();
}

class _RememberPasswordDialogState extends State<_RememberPasswordDialog> {
  final _pw = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pw = _pw.text;
    if (pw.isEmpty) {
      setState(() => _error = 'أدخل كلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: widget.user.email!, password: pw),
      );
      await AccountManager.rememberPassword(widget.user, pw);
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      final wrong = e.code == 'wrong-password' || e.code == 'invalid-credential';
      if (mounted) {
        setState(() {
          _busy = false;
          _error = wrong ? 'كلمة المرور غير صحيحة' : (e.message ?? 'تعذر التحقق');
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذر التحقق: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('حفظ الحساب للتبديل السريع',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'أدخل كلمة مرور ${widget.user.email} مرة واحدة لتتمكن من العودة إلى هذا الحساب دون إعادة كتابتها. تُحفظ مشفّرة على جهازك فقط.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pw,
              obscureText: _obscure,
              enabled: !_busy,
              autocorrect: false,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) => _busy ? null : _save(),
              decoration: InputDecoration(
                labelText: 'كلمة المرور',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('تخطي'),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}

// ===================== شاشة الانتقال بين الحسابات =====================

class AccountSwitchingScreen extends StatelessWidget {
  const AccountSwitchingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF071C33),
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF071C33), Color(0xFF0D3560)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (context, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, (1 - v) * 16),
                  child: child,
                ),
              ),
              child: ValueListenableBuilder<String>(
                valueListenable: AccountManager.switchingLabel,
                builder: (context, label, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF4D9BE6), _kAccentDark],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _kAccent.withOpacity(0.4),
                            blurRadius: 26,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      label.isEmpty
                          ? 'جارٍ التحضير لإضافة حساب...'
                          : 'جارٍ التبديل إلى $label',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===================== عناصر مشتركة =====================

class _InitialAvatar extends StatelessWidget {
  final String seed;
  final String text;
  final double radius;
  const _InitialAvatar(
      {required this.seed, required this.text, required this.radius});

  @override
  Widget build(BuildContext context) {
    final hue = (seed.hashCode % 360).abs().toDouble();
    final base = HSLColor.fromAHSL(1, hue, 0.55, 0.45).toColor();
    final light = HSLColor.fromAHSL(1, hue, 0.6, 0.6).toColor();
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [light, base],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Text(
        text.isEmpty ? '?' : text[0],
        style: TextStyle(
          fontSize: radius * 0.9,
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// بطاقة الحسابات المحفوظة في شاشة الدخول (تظهر فقط عند وجود حسابات)
class SavedAccountsCard extends StatelessWidget {
  const SavedAccountsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<SavedAccount>>(
      valueListenable: AccountManager.accounts,
      builder: (context, list, _) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'حساباتك المحفوظة',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final a in list) _SavedTile(account: a),
            ],
          ),
        );
      },
    );
  }
}

class _SavedTile extends StatelessWidget {
  final SavedAccount account;
  const _SavedTile({required this.account});

  @override
  Widget build(BuildContext context) {
    final sub = account.subtitle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => AccountManager.switchTo(account),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                _InitialAvatar(
                  seed: account.uid,
                  text: account.title,
                  radius: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.login_rounded, color: Colors.white54, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ===================== قائمة تبديل الحساب =====================

Future<void> showAccountSwitcher(BuildContext context) {
  AccountManager.refreshCurrent();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AccountSwitcherSheet(),
  );
}

class _AccountSwitcherSheet extends StatelessWidget {
  const _AccountSwitcherSheet();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF0B2542) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF071C33);
    final media = MediaQuery.of(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        padding: EdgeInsets.fromLTRB(16, 10, 16, media.padding.bottom + 16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: ValueListenableBuilder<List<SavedAccount>>(
          valueListenable: AccountManager.accounts,
          builder: (context, list, _) {
            final myUid = FirebaseAuth.instance.currentUser?.uid;
            final ordered = [
              ...list.where((a) => a.uid == myUid),
              ...list.where((a) => a.uid != myUid),
            ];
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: fg.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'الحسابات',
                  style: TextStyle(
                    color: fg,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'محادثات وإعدادات كل حساب منفصلة تماماً عن الآخر',
                  style: TextStyle(color: fg.withOpacity(0.6), fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final a in ordered)
                        _AccountTile(
                          account: a,
                          active: a.uid == myUid,
                          fg: fg,
                          dark: dark,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                _AddAccountButton(fg: fg),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  final SavedAccount account;
  final bool active;
  final Color fg;
  final bool dark;

  const _AccountTile({
    required this.account,
    required this.active,
    required this.fg,
    required this.dark,
  });

  Future<void> _switch(BuildContext context) async {
    final nav = Navigator.of(context);
    await AccountManager.ensureRemembered(context);
    if (!context.mounted) return;
    nav.pop();
    AccountManager.switchTo(account);
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('إزالة الحساب'),
          content: Text(
            'سيُزال ${account.title} من هذا الجهاز، ولن تتمكن من التبديل إليه إلا بتسجيل الدخول من جديد. الحساب نفسه لا يتأثر.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إزالة'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) AccountManager.remove(account.uid);
  }

  @override
  Widget build(BuildContext context) {
    final tileColor = active
        ? _kAccent.withOpacity(dark ? 0.22 : 0.10)
        : (dark ? Colors.white.withOpacity(0.05) : const Color(0xFFF3F6FA));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: tileColor,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: active ? null : () => _switch(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: UserLive(
              uid: account.uid,
              builder: (context, user) {
                final name = user.name.isNotEmpty ? user.name : account.title;
                final sub = user.username.isNotEmpty
                    ? '@${user.username}'
                    : account.subtitle;
                return Row(
                  children: [
                    UserAvatar(
                      user: user,
                      radius: 22,
                      openProfileOnTap: false,
                      previewOnLongPress: false,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (sub.isNotEmpty)
                            Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                color: fg.withOpacity(0.55),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (active)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: const ShapeDecoration(
                          color: _kAccent,
                          shape: StadiumBorder(),
                        ),
                        child: const Text(
                          'الحالي',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      IconButton(
                        tooltip: 'إزالة الحساب من الجهاز',
                        splashRadius: 20,
                        icon: Icon(Icons.close_rounded,
                            size: 20, color: fg.withOpacity(0.55)),
                        onPressed: () => _remove(context),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _AddAccountButton extends StatelessWidget {
  final Color fg;
  const _AddAccountButton({required this.fg});

  Future<void> _add(BuildContext context) async {
    final nav = Navigator.of(context);
    await AccountManager.ensureRemembered(context);
    if (!context.mounted) return;
    nav.pop();
    AccountManager.addAccount();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _add(context),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: fg.withOpacity(0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kAccent,
                ),
                child: const Icon(Icons.add_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                'إضافة حساب',
                style: TextStyle(
                  color: fg,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
