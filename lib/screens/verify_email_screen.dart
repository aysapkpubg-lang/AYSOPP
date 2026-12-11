import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'auth_gate.dart';
import 'username.dart';

const _pendingKey = 'pending_registration';
const _secure = FlutterSecureStorage();

// حفظ بيانات التسجيل مؤقتاً على الجهاز حتى يتم تأكيد البريد
Future<void> savePendingRegistration({
  required String uid,
  required String name,
  required String username,
}) {
  return _secure.write(
    key: _pendingKey,
    value: jsonEncode({'uid': uid, 'name': name, 'username': username}),
  );
}

// إكمال إنشاء الحساب بعد التحقق: حجز الاسم وكتابة الملف الشخصي.
// يعيد false إذا كان اسم المستخدم محجوزاً
Future<bool> completePendingRegistration(User user) async {
  final raw = await _secure.read(key: _pendingKey);
  if (raw == null) return true;
  final data = jsonDecode(raw) as Map<String, dynamic>;
  if (data['uid'] != user.uid) return true;

  final username = data['username'] as String;
  final claimed = await claimUsername(user.uid, username);
  if (!claimed) {
    await _secure.delete(key: _pendingKey);
    return false;
  }

  await FirebaseDatabase.instance.ref('users/${user.uid}').set({
    'name': data['name'],
    'username': username.toLowerCase(),
  });
  await _secure.delete(key: _pendingKey);
  return true;
}

// شاشة تظهر بعد التسجيل حتى يتم تأكيد البريد الإلكتروني
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const _bgTop = Color(0xFF071C33);
  static const _bgBottom = Color(0xFF0D3560);
  static const _accent = Color(0xFF2F7FD1);
  static const _accentDark = Color(0xFF1E5A99);

  Timer? _poll;
  Timer? _cooldown;
  int _cooldownLeft = 0;
  bool _checking = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldown?.cancel();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking || _done) return;
    if (FirebaseAuth.instance.currentUser == null) return;
    _checking = true;
    if (mounted) setState(() {});
    try {
      await FirebaseAuth.instance.currentUser!.reload();
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        if (manual) {
          _showMessage('لم يتم تأكيد البريد بعد. افتح الرابط المرسل إليك ثم حاول مجدداً');
        }
        return;
      }

      // الإكمال (حجز الاسم والملف) يتم في AuthGate قبل فتح التطبيق
      _done = true;
      _poll?.cancel();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthGate()),
        (_) => false,
      );
    } catch (e) {
      if (manual) _showMessage('تعذر التحقق الآن: $e');
    } finally {
      _checking = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _resend() async {
    if (_cooldownLeft > 0) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      _showMessage(e.code == 'too-many-requests'
          ? 'تم إرسال طلبات كثيرة، انتظر بضع دقائق ثم حاول مجدداً'
          : 'تعذر إرسال الرابط (${e.code})');
      return;
    } catch (_) {
      _showMessage('تعذر إرسال الرابط، تحقق من اتصال الإنترنت وحاول مجدداً');
      return;
    }
    _showMessage('تم إرسال رابط التحقق إلى بريدك');
    _cooldown?.cancel();
    setState(() => _cooldownLeft = 60);
    _cooldown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _cooldownLeft--);
      if (_cooldownLeft <= 0) t.cancel();
    });
  }

  Future<void> _signOut() async {
    _poll?.cancel();
    await FirebaseAuth.instance.signOut();
  }

  Widget _primaryButton() {
    return Opacity(
      opacity: _checking ? 0.85 : 1,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [_accent, _accentDark],
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
          ),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _checking ? null : () => _check(manual: true),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _checking
                    ? const SizedBox(
                        key: ValueKey('loading'),
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'تحققت، متابعة',
                        key: ValueKey('label'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgTop,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_bgTop, _bgBottom],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(22, 28, 22, 18),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: Colors.white.withOpacity(0.10)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.25),
                          blurRadius: 40,
                          offset: const Offset(0, 20),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(26),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF4D9BE6), _accentDark],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _accent.withOpacity(0.45),
                                blurRadius: 30,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.mark_email_unread_rounded,
                              color: Colors.white, size: 42),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'تحقق من بريدك',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'أرسلنا رابط التحقق إلى',
                          style: TextStyle(fontSize: 13, color: Colors.white60),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          email,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF7DB8F5),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'افتح الرسالة واضغط على الرابط، وسيُنشأ حسابك تلقائياً بعد التحقق.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white60,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _primaryButton(),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _cooldownLeft > 0 ? null : _resend,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF7DB8F5),
                          ),
                          child: Text(
                            _cooldownLeft > 0
                                ? 'إعادة الإرسال بعد $_cooldownLeft ثانية'
                                : 'إعادة إرسال الرابط',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        TextButton(
                          onPressed: _signOut,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white54,
                          ),
                          child: const Text(
                            'تسجيل الخروج',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
