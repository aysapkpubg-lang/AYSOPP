import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

// تسجيل الدخول برقم الهاتف: إدخال الرقم ثم رمز التحقق المرسل عبر SMS
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  static const _bgTop = Color(0xFF071C33);
  static const _bgBottom = Color(0xFF0D3560);
  static const _accent = Color(0xFF2F7FD1);
  static const _accentDark = Color(0xFF1E5A99);

  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _verificationId;
  bool _loading = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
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

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'رقم الهاتف غير صالح، اكتبه بصيغة دولية مثل +966500000000';
      case 'too-many-requests':
        return 'تم إرسال طلبات كثيرة، انتظر قليلاً ثم حاول مجدداً';
      case 'invalid-verification-code':
        return 'رمز التحقق غير صحيح';
      case 'session-expired':
        return 'انتهت صلاحية الرمز، اطلب رمزاً جديداً';
      default:
        return e.message ?? 'حدث خطأ';
    }
  }

  Future<void> _sendCode() async {
    if (_loading) return;
    final phone = _phone.text.trim();
    if (!phone.startsWith('+') || phone.length < 8) {
      _showError('اكتب الرقم بصيغة دولية تبدأ بـ + ورمز الدولة');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (credential) async {
          // بعض أجهزة أندرويد تستقبل الرمز تلقائياً وتكمل الدخول
          await FirebaseAuth.instance.signInWithCredential(credential);
          if (mounted) Navigator.of(context).pop();
        },
        verificationFailed: (e) {
          if (mounted) setState(() => _loading = false);
          _showError(_authMessage(e));
        },
        codeSent: (verificationId, _) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _loading = false;
          });
          _showError('تم إرسال رمز التحقق إلى هاتفك');
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
        },
      );
    } on FirebaseAuthException catch (e) {
      _showError(_authMessage(e));
    } catch (e) {
      _showError('حدث خطأ غير متوقع: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_loading || _verificationId == null) return;
    final code = _code.text.trim();
    if (code.length < 6) {
      _showError('أدخل رمز التحقق المكون من 6 أرقام');
      return;
    }
    setState(() => _loading = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
      // AuthGate يكمل الباقي تلقائياً عند تغيّر حالة الدخول
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      _showError(_authMessage(e));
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

  Widget _button(String label, VoidCallback? onTap) {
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
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _loading ? null : onTap,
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
                  : Text(
                      label,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final codeSent = _verificationId != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgTop,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text('تسجيل الدخول بالهاتف'),
        ),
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
                        Text(
                          codeSent ? 'أدخل رمز التحقق' : 'أدخل رقم هاتفك',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 22),
                        if (!codeSent)
                          TextField(
                            controller: _phone,
                            enabled: !_loading,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.left,
                            style: const TextStyle(color: Colors.white),
                            decoration: _decoration(
                              'رقم الهاتف',
                              Icons.phone_outlined,
                              helper: 'مثال: +966500000000',
                            ),
                          )
                        else
                          TextField(
                            controller: _code,
                            enabled: !_loading,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.left,
                            style: const TextStyle(color: Colors.white),
                            decoration: _decoration(
                              'رمز التحقق',
                              Icons.sms_outlined,
                            ),
                            onSubmitted: (_) => _verifyCode(),
                          ),
                        const SizedBox(height: 24),
                        _button(
                          codeSent ? 'تحقق ودخول' : 'إرسال الرمز',
                          codeSent ? _verifyCode : _sendCode,
                        ),
                        if (codeSent)
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => setState(() {
                                      _verificationId = null;
                                      _code.clear();
                                    }),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF7DB8F5),
                            ),
                            child: const Text('تغيير الرقم',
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
