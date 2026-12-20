import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/phone_login/phone_login_cubit.dart';
import '../blocs/phone_login/phone_login_state.dart';

// تسجيل الدخول برقم الهاتف: إدخال الرقم ثم رمز التحقق المرسل عبر SMS
class PhoneLoginScreen extends StatelessWidget {
  const PhoneLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => PhoneLoginCubit(),
      child: const _PhoneLoginView(),
    );
  }
}

class _PhoneLoginView extends StatefulWidget {
  const _PhoneLoginView();

  @override
  State<_PhoneLoginView> createState() => _PhoneLoginViewState();
}

class _PhoneLoginViewState extends State<_PhoneLoginView> {
  static const _bgTop = Color(0xFF071C33);
  static const _bgBottom = Color(0xFF0D3560);
  static const _accent = Color(0xFF2F7FD1);
  static const _accentDark = Color(0xFF1E5A99);

  final _phone = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  void _sendCode() {
    final cubit = context.read<PhoneLoginCubit>();
    if (cubit.state.loading) return;
    FocusScope.of(context).unfocus();
    cubit.sendCode(_phone.text);
  }

  void _verifyCode() {
    context.read<PhoneLoginCubit>().verifyCode(_code.text);
  }

  void _changeNumber() {
    _code.clear();
    context.read<PhoneLoginCubit>().changeNumber();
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

  Widget _button(String label, bool loading, VoidCallback onTap) {
    return Opacity(
      opacity: loading ? 0.85 : 1,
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
            onTap: loading ? null : onTap,
            child: Center(
              child: loading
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
    return MultiBlocListener(
      listeners: [
        BlocListener<PhoneLoginCubit, PhoneLoginState>(
          listenWhen: (a, b) => a.notice != b.notice && b.notice != null,
          listener: (_, state) => _showMessage(state.notice!.message),
        ),
        BlocListener<PhoneLoginCubit, PhoneLoginState>(
          listenWhen: (a, b) => !a.signedIn && b.signedIn,
          listener: (context, _) => Navigator.of(context).pop(),
        ),
      ],
      child: BlocBuilder<PhoneLoginCubit, PhoneLoginState>(
        builder: (context, state) => _page(state),
      ),
    );
  }

  Widget _page(PhoneLoginState state) {
    final codeSent = state.codeSent;
    final loading = state.loading;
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
                            enabled: !loading,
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
                            enabled: !loading,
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
                          loading,
                          codeSent ? _verifyCode : _sendCode,
                        ),
                        if (codeSent)
                          TextButton(
                            onPressed: loading ? null : _changeNumber,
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
