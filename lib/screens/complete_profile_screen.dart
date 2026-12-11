import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'username.dart';

// شاشة تظهر للمستخدم الجديد عبر Google أو الهاتف لاختيار الاسم واسم المستخدم
class CompleteProfileScreen extends StatefulWidget {
  final VoidCallback onDone;
  const CompleteProfileScreen({super.key, required this.onDone});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  static const _bgTop = Color(0xFF071C33);
  static const _bgBottom = Color(0xFF0D3560);
  static const _accent = Color(0xFF2F7FD1);
  static const _accentDark = Color(0xFF1E5A99);

  final _name = TextEditingController();
  final _username = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // تعبئة الحقول مسبقاً من حساب Google (الاسم، واسم المستخدم من البريد) مع إمكانية التعديل
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim() ?? '';
    if (displayName.isNotEmpty) _name.text = displayName;
    final email = user?.email ?? '';
    if (email.contains('@')) {
      // اسم مستخدم تلقائي: user + 7 أرقام عشوائية، ويمكن للمستخدم تعديله
      final random = Random();
      final digits = List.generate(7, (_) => random.nextInt(10)).join();
      _username.text = 'user$digits';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  Future<void> _save() async {
    if (_loading) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final name = _name.text.trim();
    if (name.isEmpty) {
      _showError('أدخل الاسم');
      return;
    }
    final usernameError = validateUsername(_username.text);
    if (usernameError != null) {
      _showError(usernameError);
      return;
    }

    setState(() => _loading = true);
    try {
      // إذا كان الاسم مستخدماً نضيف 5 أرقام عشوائية ونحاول مجدداً
      final base = _username.text.trim().toLowerCase();
      var username = base;
      var claimed = await claimUsername(user.uid, username);
      final random = Random();
      for (var i = 0; i < 5 && !claimed; i++) {
        final digits = List.generate(5, (_) => random.nextInt(10)).join();
        username = '$base$digits';
        claimed = await claimUsername(user.uid, username);
      }
      if (!claimed) {
        _showError('تعذر حجز اسم مستخدم، جرّب اسماً آخر');
        return;
      }
      if (mounted) _username.text = username;
      await FirebaseDatabase.instance.ref('users/${user.uid}').set({
        'name': name,
        'username': username,
      });
      widget.onDone();
    } on FirebaseException catch (e) {
      _showError('خطأ في قاعدة البيانات: ${e.message ?? e.code}');
    } catch (e) {
      _showError('حدث خطأ غير متوقع: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon, {String? helper}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      helperText: helper,
      helperStyle: const TextStyle(color: Colors.white54, fontSize: 11),
      labelStyle: const TextStyle(color: Colors.white60),
      floatingLabelStyle: const TextStyle(color: Color(0xFF7DB8F5)),
      prefixIcon: Icon(icon, color: Colors.white54, size: 20),
      filled: true,
      fillColor: Colors.white.withOpacity(0.07),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: border(Colors.white.withOpacity(0.10)),
      focusedBorder: border(const Color(0xFF4D9BE6), 1.6),
      border: border(Colors.white.withOpacity(0.10)),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'أكمل بيانات حسابك',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'اختر اسمك واسم المستخدم قبل بدء المحادثة',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.white60),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _name,
                          enabled: !_loading,
                          style: const TextStyle(color: Colors.white),
                          decoration:
                              _decoration('الاسم', Icons.person_outline_rounded),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _username,
                          enabled: !_loading,
                          autocorrect: false,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          style: const TextStyle(color: Colors.white),
                          decoration: _decoration(
                            'اسم المستخدم',
                            Icons.alternate_email_rounded,
                            helper: '3 أحرف على الأقل، إنجليزية وأرقام و _',
                          ),
                          onSubmitted: (_) => _save(),
                        ),
                        const SizedBox(height: 24),
                        Opacity(
                          opacity: _loading ? 0.85 : 1,
                          child: Container(
                            height: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                colors: [_accent, _accentDark],
                                begin: Alignment.centerRight,
                                end: Alignment.centerLeft,
                              ),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: _loading ? null : _save,
                                child: Center(
                                  child: _loading
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.6,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text(
                                          'حفظ والمتابعة',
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
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () => FirebaseAuth.instance.signOut(),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white54,
                          ),
                          child: const Text('تسجيل الخروج',
                              style: TextStyle(fontSize: 13)),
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
