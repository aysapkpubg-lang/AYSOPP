import '../chat_api/profile_extra.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'profile_widgets.dart';

/// الحد الأقصى لأحرف السيرة الذاتية
const int kMaxBioLength = 300;

/// بطاقة السيرة الذاتية في الملف الشخصي، للعرض فقط.
/// تُقرأ من الخادم، وتُعدَّل من شاشة تعديل الملف الشخصي. النص دائماً في الوسط.
class BioCard extends StatefulWidget {
  const BioCard({super.key, required this.uid, this.editable = false});

  final String uid;

  /// محفوظ للتوافق مع الاستدعاءات القديمة؛ التعديل صار من شاشة التعديل
  final bool editable;

  @override
  State<BioCard> createState() => _BioCardState();
}

class _BioCardState extends State<BioCard> {
  late final Future<Map<String, dynamic>?> _future =
      fetchProfileExtra(widget.uid);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        final raw = snap.data?['bio'];
        final text = raw is String ? raw.trim() : '';
        // لا تظهر أثناء التحميل، ولا إن كانت فارغة
        final visible = snap.hasData && text.isNotEmpty;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible
              ? _card(context, text)
              : const SizedBox(width: double.infinity),
        );
      },
    );
  }

  Widget _card(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: profileCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.badge_outlined, size: 19, color: scheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'السيرة الذاتية',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            textDirection: _directionOf(text),
            style: const TextStyle(fontSize: 14, height: 1.7),
          ),
        ],
      ),
    );
  }
}

// اتجاه النص حسب أول حرف: عربي من اليمين، ولاتيني من اليسار
TextDirection _directionOf(String text) {
  final first = RegExp(r'[A-Za-z\u0590-\u08FF]').firstMatch(text)?.group(0);
  return first != null && RegExp(r'[A-Za-z]').hasMatch(first)
      ? TextDirection.ltr
      : TextDirection.rtl;
}
