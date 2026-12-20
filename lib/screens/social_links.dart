import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'profile_widgets.dart';

/// منصة تواصل واحدة. المحفوظ في social_links/<uid>/<id> هو المعرّف فقط
/// وليس رابطاً كاملاً، حتى لا يستطيع أحد وضع رابط لموقع آخر
class SocialPlatform {
  const SocialPlatform(
      this.id, this.label, this.hint, this.icon, this.colors, this.parse);

  final String id;
  final String label;
  final String hint;
  final IconData icon;
  final List<Color> colors;

  /// يحوّل ما كتبه المستخدم إلى القيمة المحفوظة، أو null إن كان غير صالح
  final String? Function(String input) parse;
}

// يقبل المعرّف مباشرة أو @معرّف أو رابط الحساب
String? _handle(String input, String domain, int min, int max) {
  var v = input.trim();
  final url = RegExp(
          '^(?:https?://)?(?:www\\.)?${RegExp.escape(domain)}/@?([^/?#]+)/?(?:[?#].*)?\$',
          caseSensitive: false)
      .firstMatch(v);
  if (url != null) v = url.group(1)!;
  if (v.startsWith('@')) v = v.substring(1);
  return RegExp('^[A-Za-z0-9._]{$min,$max}\$').hasMatch(v) ? v : null;
}

// ديسكورد: رابط دعوة لسيرفر، أو اسم المستخدم
String? _discord(String input) {
  var v = input.trim();
  final invite = RegExp(
          r'^(?:https?://)?(?:www\.)?(?:discord\.gg|discord\.com/invite)/([A-Za-z0-9-]{2,32})/?$',
          caseSensitive: false)
      .firstMatch(v);
  if (invite != null) return 'discord.gg/${invite.group(1)}';
  if (v.startsWith('@')) v = v.substring(1);
  v = v.toLowerCase();
  return RegExp(r'^[a-z0-9._]{2,32}$').hasMatch(v) ? v : null;
}

/// المنصات المدعومة: تستخدمها بطاقة الروابط وشاشة تعديل الملف الشخصي
final List<SocialPlatform> kSocialPlatforms = [
  SocialPlatform(
    'tiktok',
    'تيك توك',
    '@username أو رابط الحساب',
    Icons.music_note_rounded,
    const [Color(0xFF111111), Color(0xFF33343A)],
    (v) => _handle(v, 'tiktok.com', 2, 24),
  ),
  SocialPlatform(
    'instagram',
    'إنستغرام',
    '@username أو رابط الحساب',
    Icons.camera_alt_rounded,
    const [Color(0xFF8134AF), Color(0xFFDD2A7B), Color(0xFFF58529)],
    (v) => _handle(v, 'instagram.com', 1, 30),
  ),
  const SocialPlatform(
    'discord',
    'ديسكورد',
    'اسم المستخدم أو رابط دعوة',
    Icons.headset_mic_rounded,
    [Color(0xFF5865F2), Color(0xFF7983F5)],
    _discord,
  ),
];

/// بطاقة روابط التواصل في الملف الشخصي، للعرض والفتح فقط.
/// تُعدَّل من شاشة تعديل الملف الشخصي. لا تظهر إن كانت فارغة.
class SocialLinksCard extends StatefulWidget {
  const SocialLinksCard(
      {super.key, required this.uid, this.editable = false});

  final String uid;

  /// محفوظ للتوافق مع الاستدعاءات القديمة؛ التعديل صار من شاشة التعديل
  final bool editable;

  @override
  State<SocialLinksCard> createState() => _SocialLinksCardState();
}

class _SocialLinksCardState extends State<SocialLinksCard> {
  late final DatabaseReference _ref =
      FirebaseDatabase.instance.ref('social_links/${widget.uid}');
  late final Stream<DatabaseEvent> _stream = _ref.onSaved;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(SocialPlatform p, String value) async {
    final url = switch (p.id) {
      'tiktok' => 'https://www.tiktok.com/@$value',
      'instagram' => 'https://www.instagram.com/$value',
      _ => value.startsWith('discord.gg/') ? 'https://$value' : null,
    };
    // اسم مستخدم ديسكورد ليس له رابط، فننسخه
    if (url == null) {
      await Clipboard.setData(ClipboardData(text: value));
      _snack('تم نسخ اسم مستخدم ديسكورد: $value');
      return;
    }
    try {
      final ok = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
      if (!ok) _snack('تعذر فتح الرابط');
    } catch (_) {
      _snack('تعذر فتح الرابط');
    }
  }

  Widget _button(SocialPlatform p, String value) {
    final radius = BorderRadius.circular(16);
    return Ink(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          colors: p.colors,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: () => _open(p, value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(p.icon, size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Text(p.label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(Map<String, String> links) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: profileCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded,
                  size: 19, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('روابط التواصل',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in kSocialPlatforms)
                if (links[p.id] != null) _button(p, links[p.id]!),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _stream,
      builder: (context, snap) {
        final links = <String, String>{};
        final v = snap.data?.snapshot.value;
        if (v is Map) {
          for (final p in kSocialPlatforms) {
            final raw = v[p.id];
            // نعيد الفحص عند العرض أيضاً ولا نثق بما في القاعدة
            final clean = raw is String ? p.parse(raw) : null;
            if (clean != null) links[p.id] = clean;
          }
        }
        final visible = snap.hasData && links.isNotEmpty;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible ? _card(links) : const SizedBox(width: double.infinity),
        );
      },
    );
  }
}
