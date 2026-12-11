import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// قناة تقرأ بصمة توقيع التطبيق المثبّت من النظام (انظر MainActivity.java)
const MethodChannel _signatureChannel = MethodChannel('aysopp/signature');

// تعرض بصمات SHA-1 و SHA-256 للنسخة المثبّتة، لمطابقتها مع Firebase
Future<void> showSignatureSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _SignatureSheet(),
  );
}

class _SignatureSheet extends StatefulWidget {
  const _SignatureSheet();

  @override
  State<_SignatureSheet> createState() => _SignatureSheetState();
}

class _SignatureSheetState extends State<_SignatureSheet> {
  static const Color _panel = Color(0xFF0B2542);
  static const Color _accent = Color(0xFF2F7FD1);

  late final Future<Map<String, dynamic>> _future = _load();

  Future<Map<String, dynamic>> _load() async {
    final raw = await _signatureChannel.invokeMapMethod<String, dynamic>('get');
    return raw ?? <String, dynamic>{};
  }

  List<String> _list(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is List) return value.map((e) => e.toString()).toList();
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.fingerprint_rounded,
                          color: Color(0xFF7DB8F5), size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'بصمة توقيع التطبيق',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FutureBuilder<Map<String, dynamic>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        ),
                      );
                    }
                    if (snap.hasError || snap.data == null) {
                      return Text(
                        'تعذر قراءة البصمة: ${snap.error}',
                        style: const TextStyle(color: Colors.white70),
                      );
                    }
                    final data = snap.data!;
                    final sha1 = _list(data, 'sha1');
                    final sha256 = _list(data, 'sha256');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'الحزمة: ${data['package'] ?? ''}',
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 12.5),
                        ),
                        const SizedBox(height: 12),
                        for (final v in sha1) _FingerprintTile('SHA-1', v),
                        for (final v in sha256) _FingerprintTile('SHA-256', v),
                        if (sha1.isEmpty && sha256.isEmpty)
                          const Text('لا توجد بصمة متاحة',
                              style: TextStyle(color: Colors.white70)),
                        const SizedBox(height: 4),
                        const Text(
                          'لتسجيل الدخول بجوجل: يجب أن تكون بصمة SHA-1 مضافة في Firebase لهذا التطبيق.',
                          style: TextStyle(
                              color: Colors.white54, fontSize: 12, height: 1.5),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FingerprintTile extends StatefulWidget {
  const _FingerprintTile(this.label, this.value);

  final String label;
  final String value;

  @override
  State<_FingerprintTile> createState() => _FingerprintTileState();
}

class _FingerprintTileState extends State<_FingerprintTile> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.label,
                  style: const TextStyle(
                    color: Color(0xFF7DB8F5),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  widget.value,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    height: 1.45,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            splashRadius: 20,
            tooltip: 'نسخ',
            onPressed: _copy,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                _copied ? Icons.check_rounded : Icons.copy_rounded,
                key: ValueKey(_copied),
                color: _copied ? const Color(0xFF4CD08A) : Colors.white70,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
