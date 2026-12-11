import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'account_manager.dart';
import 'social_auth.dart';
import 'username.dart';
import 'verify_email_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isLogin = true;
  bool _loading = false;
  bool _obscure = true;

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

  Future<void> _submit() async {
    if (_loading) return;
    if (_email.text.trim().isEmpty || _password.text.trim().isEmpty) {
      _showError('أدخل البريد الإلكتروني وكلمة المرور');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      if (_isLogin) {
        await _login();
        return;
      }
      await _register();
    } on FirebaseAuthException catch (e) {
      _showError(_authMessage(e));
    } on FirebaseException catch (e) {
      _showError('خطأ في قاعدة البيانات: ${e.message ?? e.code}');
    } catch (e) {
      _showError('حدث خطأ غير متوقع: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    // التحقق من المدخلات محلياً قبل أي طلب للخادم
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

    final password = _password.text.trim();
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: _email.text.trim(),
      password: password,
    );
    final user = cred.user!;
    // نحفظ الحساب على الجهاز ليمكن التبديل إليه لاحقاً
    await AccountManager.rememberPassword(user, password);

    // لا تُكتب بيانات في قاعدة البيانات قبل التحقق، ونحفظها مؤقتاً على الجهاز
    await savePendingRegistration(
      uid: user.uid,
      name: name,
      username: _username.text.trim(),
    );
    await user.sendEmailVerification();
    // بعد إنشاء الحساب تظهر تلقائياً شاشة التحقق من البريد (AuthGate)
  }

  Future<void> _login() async {
    // بعد الدخول، AuthGate يختار: شاشة التحقق لغير الموثّق، أو إكمال الحساب ثم التطبيق
    final password = _password.text.trim();
    final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: _email.text.trim(),
      password: password,
    );
    // نحفظ كلمة المرور مشفّرة على الجهاز للتبديل السريع بين الحسابات
    final user = cred.user;
    if (user != null) await AccountManager.rememberPassword(user, password);
  }

  // إرسال رابط إعادة تعيين كلمة المرور إلى البريد المدخل
  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      _showError('أدخل بريدك الإلكتروني أولاً');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _showError('تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك');
    } on FirebaseAuthException catch (e) {
      _showError(_authMessage(e));
    } catch (e) {
      _showError('تعذر إرسال الرابط: $e');
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'هذا البريد مسجّل مسبقاً';
      case 'invalid-email':
        return 'البريد الإلكتروني غير صالح';
      case 'weak-password':
        return 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'البريد أو كلمة المرور غير صحيحة';
      default:
        return e.message ?? 'حدث خطأ';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  // ===================== الواجهة =====================
  static const Color _bgTop = Color(0xFF071C33);
  static const Color _bgBottom = Color(0xFF0D3560);
  static const Color _accent = Color(0xFF2F7FD1);
  static const Color _accentDark = Color(0xFF1E5A99);

  void _switchMode(bool login) {
    if (_loading || _isLogin == login) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLogin = login);
  }

  InputDecoration _decoration({
    required String label,
    required IconData icon,
    String? helper,
    Widget? suffix,
  }) {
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
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white.withOpacity(0.07),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: border(Colors.white.withOpacity(0.10)),
      focusedBorder: border(const Color(0xFF4D9BE6), 1.6),
      border: border(Colors.white.withOpacity(0.10)),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? helper,
    bool obscure = false,
    bool ltr = false,
    TextInputType? type,
    TextInputAction action = TextInputAction.next,
    Iterable<String>? autofill,
    Widget? suffix,
    VoidCallback? onSubmit,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: type,
      enabled: !_loading,
      autocorrect: false,
      enableSuggestions: !obscure,
      textInputAction: action,
      autofillHints: autofill,
      textDirection: ltr ? TextDirection.ltr : null,
      textAlign: ltr ? TextAlign.left : TextAlign.start,
      cursorColor: const Color(0xFF7DB8F5),
      style: const TextStyle(color: Colors.white, fontSize: 15),
      onSubmitted: (_) {
        if (onSubmit != null) {
          onSubmit();
        } else {
          FocusScope.of(context).nextFocus();
        }
      },
      decoration:
          _decoration(label: label, icon: icon, helper: helper, suffix: suffix),
    );
  }

  Widget _modeToggle() {
    Widget seg(String text, bool login) {
      final selected = _isLogin == login;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _switchMode(login),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? _accentDark : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: _accent.withOpacity(0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : Colors.white60,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          seg('تسجيل الدخول', true),
          seg('حساب جديد', false),
        ],
      ),
    );
  }

  Widget _logo() {
    return Column(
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
          child: const Icon(Icons.chat_bubble_rounded,
              color: Colors.white, size: 42),
        ),
        const SizedBox(height: 18),
        const Text(
          'AYSOPP',
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: 5,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'تواصل مع أصدقائك بسهولة وأمان',
          style: TextStyle(fontSize: 13, color: Colors.white60),
        ),
      ],
    );
  }

  Widget _submitButton() {
    final label = _isLogin ? 'تسجيل الدخول' : 'إنشاء الحساب';
    return Opacity(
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
            onTap: _loading ? null : _submit,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _loading
                    ? const SizedBox(
                        key: ValueKey('loading'),
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        label,
                        key: ValueKey(label),
                        style: const TextStyle(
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgTop,
        body: Stack(
          children: [
            // خلفية متدرجة
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_bgTop, _bgBottom],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            // توهّج لوني ناعم في الزوايا
            Positioned(
              top: -90,
              left: -70,
              child: _glow(260, _accent.withOpacity(0.28)),
            ),
            Positioned(
              bottom: -110,
              right: -80,
              child: _glow(300, const Color(0xFF7C4DFF).withOpacity(0.16)),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, child) => Opacity(
                        opacity: v,
                        child: Transform.translate(
                          offset: Offset(0, (1 - v) * 28),
                          child: child,
                        ),
                      ),
                      child: _content(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glow(double size, Color color) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withOpacity(0)]),
        ),
      ),
    );
  }

  // تسجيل الدخول بحساب Google
  Future<void> _googleSignIn() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await signInWithGoogle();
      // AuthGate يكمل الباقي تلقائياً عند تغيّر حالة الدخول
    } on FirebaseAuthException catch (e) {
      _showError(_authMessage(e));
    } catch (e) {
      _showError('تعذر تسجيل الدخول بحساب Google: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _socialButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _loading ? null : onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _socialSection() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: Colors.white.withOpacity(0.15))),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text('أو',
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
            ),
            Expanded(child: Divider(color: Colors.white.withOpacity(0.15))),
          ],
        ),
        const SizedBox(height: 14),
        _socialButton(
          label: 'المتابعة بحساب Google',
          icon: Icons.g_mobiledata_rounded,
          onTap: _googleSignIn,
        ),
      ],
    );
  }

  Widget _content() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _logo(),
        const SizedBox(height: 28),
        const SavedAccountsCard(),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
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
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _modeToggle(),
                const SizedBox(height: 22),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Column(
                    key: ValueKey(_isLogin),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isLogin ? 'أهلاً بعودتك 👋' : 'أنشئ حسابك الجديد',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isLogin
                            ? 'سجّل الدخول لمتابعة محادثاتك'
                            : 'ثوانٍ قليلة وتبدأ المحادثة',
                        style: const TextStyle(
                            fontSize: 13, color: Colors.white60),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                AnimatedSize(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    children: [
                      if (!_isLogin) ...[
                        _field(
                          controller: _name,
                          label: 'الاسم',
                          icon: Icons.person_outline_rounded,
                          autofill: const [AutofillHints.name],
                        ),
                        const SizedBox(height: 14),
                        _field(
                          controller: _username,
                          label: 'اسم المستخدم',
                          icon: Icons.alternate_email_rounded,
                          helper: '3 أحرف على الأقل، إنجليزية وأرقام و _',
                          ltr: true,
                          autofill: const [AutofillHints.newUsername],
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
                ),
                _field(
                  controller: _email,
                  label: 'البريد الإلكتروني',
                  icon: Icons.mail_outline_rounded,
                  type: TextInputType.emailAddress,
                  ltr: true,
                  autofill: const [AutofillHints.email],
                ),
                const SizedBox(height: 14),
                _field(
                  controller: _password,
                  label: 'كلمة المرور',
                  icon: Icons.lock_outline_rounded,
                  helper: _isLogin ? null : '6 أحرف على الأقل',
                  obscure: _obscure,
                  ltr: true,
                  action: TextInputAction.done,
                  autofill: _isLogin
                      ? const [AutofillHints.password]
                      : const [AutofillHints.newPassword],
                  onSubmit: _loading ? null : _submit,
                  suffix: IconButton(
                    splashRadius: 20,
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.white54,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                if (_isLogin)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _loading ? null : _resetPassword,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF7DB8F5),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      child: const Text('نسيت كلمة المرور؟',
                          style: TextStyle(fontSize: 13)),
                    ),
                  )
                else
                  const SizedBox(height: 12),
                const SizedBox(height: 4),
                _submitButton(),
                const SizedBox(height: 18),
                _socialSection(),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _loading ? null : () => _switchMode(!_isLogin),
                  style: TextButton.styleFrom(
                      foregroundColor: Colors.white70),
                  child: Text(
                    _isLogin
                        ? 'ليس لديك حساب؟ أنشئ حساباً'
                        : 'لديك حساب؟ سجّل الدخول',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
