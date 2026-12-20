import 'dart:async';

import 'package:flutter/material.dart';

import '../mivo/mivo_firebase.dart';

/// شاشة التحقق من البريد لنظام ميفو.
/// تظهر بعد إنشاء الحساب أو عند الدخول بحساب لم يُوثَّق بريده بعد.
/// تفحص الحالة تلقائياً كل 5 ثوانٍ، وعند الضغط على الرابط تستدعي [onVerified].
class MivoVerifyEmailScreen extends StatefulWidget {
  const MivoVerifyEmailScreen({
    super.key,
    required this.onVerified,
    required this.onBack,
  });

  final VoidCallback onVerified;

  /// يُستدعى عند "تغيير الحساب"، والمتوقع أن يسجّل الخروج.
  final VoidCallback onBack;

  @override
  State<MivoVerifyEmailScreen> createState() => _MivoVerifyEmailScreenState();
}

class _MivoVerifyEmailScreenState extends State<MivoVerifyEmailScreen> {
  static const Color _bg = Color(0xFF000000);
  static const Color _surface = Color(0xFF141414);
  static const Color _border = Color(0x33FFFFFF);
  static const Color _muted = Color(0xFF9E9E9E);
  static const int _resendSeconds = 60;

  Timer? _cooldown;
  int _left = 0;
  bool _checking = false;
  bool _sending = false;
  bool _verified = false;
  String _email = '';

  @override
  void initState() {
    super.initState();
    _loadEmail();
    // إن فشل إرسال الرابط بعد التسجيل يظهر السبب هنا فوراً
    final pending = MivoAuth.pendingVerificationError;
    if (pending != null) {
      MivoAuth.pendingVerificationError = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showMessage('لم يُرسل الرابط: $pending');
      });
    }
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    super.dispose();
  }

  Future<void> _loadEmail() async {
    final user = await MivoAuth.refreshCurrentUser();
    if (mounted) setState(() => _email = user?.email ?? '');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF262626),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  Future<void> _check() async {
    if (_checking || _verified) return;
    setState(() => _checking = true);
    var verified = false;
    try {
      final user = await MivoAuth.refreshCurrentUser();
      verified = user != null && user.emailVerified;
    } catch (_) {
      // نترك للمستخدم إعادة المحاولة بالزر
    }
    if (!mounted) return;
    setState(() => _checking = false);

    if (verified) {
      _verified = true;
      widget.onVerified();
      return;
    }
    _showMessage('لم يُتحقق من البريد بعد، افتح الرابط ثم حاول مجدداً');
  }

  Future<void> _resend() async {
    if (_sending || _left > 0) return;
    setState(() => _sending = true);
    final error = await MivoAuth.resendVerification();
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      _showMessage(error);
      return;
    }
    _showMessage('أرسلنا رابطاً جديداً إلى بريدك');
    _startCooldown();
  }

  void _startCooldown() {
    _cooldown?.cancel();
    setState(() => _left = _resendSeconds);
    _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_left <= 1) {
        timer.cancel();
        setState(() => _left = 0);
      } else {
        setState(() => _left--);
      }
    });
  }

  Widget _primaryButton() {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _checking ? null : () => _check(),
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
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'تحققت من بريدي',
                      key: ValueKey('label'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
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
    final canResend = !_sending && _left == 0;
    final resendLabel = _left > 0
        ? 'إعادة الإرسال بعد $_left ثانية'
        : 'إعادة إرسال الرابط';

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
            tooltip: 'تغيير الحساب',
            onPressed: _checking ? null : widget.onBack,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0A0A),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: _border),
                          ),
                          child: const Icon(
                            Icons.mark_email_unread_rounded,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'تحقق من بريدك الإلكتروني',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'أرسلنا رابط التحقق إلى',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: _muted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _email.isEmpty ? '—' : _email,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'افتح الرابط في الرسالة ثم اضغط الزر أدناه. '
                        'إن لم تجد الرسالة فتحقق من مجلد الرسائل غير المرغوبة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: _muted, height: 1.6),
                      ),
                      const SizedBox(height: 24),
                      _primaryButton(),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: canResend ? _resend : null,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          disabledForegroundColor: _muted,
                        ),
                        child: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white70,
                                ),
                              )
                            : Text(resendLabel,
                                style: const TextStyle(fontSize: 13)),
                      ),
                    ],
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
