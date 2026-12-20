import 'package:flutter/material.dart';

import '../mivo/mivo_firebase.dart';

/// شاشة تسجيل الدخول لنظام ميفو، بنفس بنية شاشة الدردشات بألوان أبيض وأسود.
/// تعمل مباشرة مع Firebase ميفو، وعند النجاح تستدعي [onLoggedIn].
class MivoLoginScreen extends StatefulWidget {
  const MivoLoginScreen({
    super.key,
    required this.onLoggedIn,
    required this.onBack,
  });

  final VoidCallback onLoggedIn;
  final VoidCallback onBack;

  @override
  State<MivoLoginScreen> createState() => _MivoLoginScreenState();
}

class _MivoLoginScreenState extends State<MivoLoginScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isLogin = true;
  bool _obscure = true;
  bool _loading = false;

  static const Color _bg = Color(0xFF000000);
  static const Color _surface = Color(0xFF141414);
  static const Color _border = Color(0x33FFFFFF);
  static const Color _muted = Color(0xFF9E9E9E);

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF262626),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  void _switchMode(bool login) {
    if (_loading || _isLogin == login) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLogin = login);
  }

  Future<void> _submit() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final password = _password.text;

    // تحقق بسيط قبل الإرسال
    if (email.isEmpty || password.isEmpty) {
      _showMessage('اكتب البريد وكلمة المرور');
      return;
    }
    if (!_isLogin) {
      if (_name.text.trim().isEmpty) {
        _showMessage('اكتب اسمك');
        return;
      }
      final username = _username.text.trim();
      if (!RegExp(r'^[A-Za-z0-9_]{3,}$').hasMatch(username)) {
        _showMessage('اسم المستخدم 3 أحرف على الأقل، إنجليزية وأرقام و _');
        return;
      }
      if (password.length < 6) {
        _showMessage('كلمة المرور 6 أحرف على الأقل');
        return;
      }
    }

    setState(() => _loading = true);
    final error = _isLogin
        ? await MivoAuth.signIn(email: email, password: password)
        : await MivoAuth.signUp(
            name: _name.text.trim(),
            username: _username.text.trim(),
            email: email,
            password: password,
          );
    if (!mounted) return;
    setState(() => _loading = false);

    if (error != null) {
      _showMessage(error);
      return;
    }
    widget.onLoggedIn();
  }

  Future<void> _googleSubmit() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    final error = await MivoAuth.signInWithGoogle();
    if (!mounted) return;
    setState(() => _loading = false);
    if (error == null) {
      widget.onLoggedIn();
      return;
    }
    // نص فارغ يعني أن المستخدم ألغى الاختيار، فلا تظهر رسالة
    if (error.isNotEmpty) _showMessage(error);
  }

  Future<void> _resetPassword() async {
    if (_loading) return;
    final error = await MivoAuth.resetPassword(_email.text.trim());
    if (!mounted) return;
    _showMessage(error ?? 'أرسلنا رابط استعادة كلمة المرور إلى بريدك');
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
      helperStyle: const TextStyle(color: _muted, fontSize: 11),
      labelStyle: const TextStyle(color: _muted),
      floatingLabelStyle: const TextStyle(color: Colors.white),
      prefixIcon: Icon(icon, color: _muted, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: border(_border),
      focusedBorder: border(Colors.white, 1.6),
      border: border(_border),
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
      cursorColor: Colors.white,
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
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.black : _muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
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
            color: Colors.white,
          ),
          child: const Icon(Icons.play_arrow_rounded,
              color: Colors.black, size: 52),
        ),
        const SizedBox(height: 18),
        const Text(
          'MIVO',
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
          'شاهد وانشر الفيديوهات القصيرة',
          style: TextStyle(fontSize: 13, color: _muted),
        ),
      ],
    );
  }

  Widget _orDivider() {
    return const Row(
      children: [
        Expanded(child: Divider(color: _border, thickness: 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('أو', style: TextStyle(color: _muted, fontSize: 12)),
        ),
        Expanded(child: Divider(color: _border, thickness: 1)),
      ],
    );
  }

  Widget _googleButton() {
    return Opacity(
      opacity: _loading ? 0.6 : 1,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _loading ? null : _googleSubmit,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.g_mobiledata_rounded, color: Colors.white, size: 30),
                SizedBox(width: 8),
                Text(
                  'المتابعة بحساب Google',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
          color: Colors.white,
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
                          color: Colors.black,
                        ),
                      )
                    : Text(
                        label,
                        key: ValueKey(label),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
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
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward_rounded),
            onPressed: _loading ? null : widget.onBack,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding:
                  const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _logo(),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0A0A),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: _border),
                      ),
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _modeToggle(),
                            const SizedBox(height: 22),
                            Text(
                              _isLogin ? 'أهلاً بعودتك' : 'أنشئ حسابك الجديد',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isLogin
                                  ? 'سجّل الدخول لمتابعة الفيديوهات'
                                  : 'ثوانٍ قليلة وتبدأ المشاهدة',
                              style: const TextStyle(
                                  fontSize: 13, color: _muted),
                            ),
                            const SizedBox(height: 18),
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
                              onSubmit: _submit,
                              suffix: IconButton(
                                splashRadius: 20,
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  color: _muted,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            if (_isLogin)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: _loading ? null : _resetPassword,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white70,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                  ),
                                  child: const Text('نسيت كلمة المرور؟',
                                      style: TextStyle(fontSize: 13)),
                                ),
                              )
                            else
                              const SizedBox(height: 12),
                            const SizedBox(height: 4),
                            _submitButton(),
                            const SizedBox(height: 14),
                            _orDivider(),
                            const SizedBox(height: 14),
                            _googleButton(),
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: _loading
                                  ? null
                                  : () => _switchMode(!_isLogin),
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
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
