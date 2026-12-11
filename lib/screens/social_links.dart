import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'profile_widgets.dart';

/// منصة تواصل واحدة. المحفوظ في social_links/<uid>/<id> هو المعرّف فقط
/// وليس رابطاً كاملاً، حتى لا يستطيع أحد وضع رابط لموقع آخر
class _Platform {
  const _Platform(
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

final List<_Platform> _platforms = [
  _Platform(
    'tiktok',
    'تيك توك',
    '@username أو رابط الحساب',
    Icons.music_note_rounded,
    const [Color(0xFF111111), Color(0xFF33343A)],
    (v) => _handle(v, 'tiktok.com', 2, 24),
  ),
  _Platform(
    'instagram',
    'إنستغرام',
    '@username أو رابط الحساب',
    Icons.camera_alt_rounded,
    const [Color(0xFF8134AF), Color(0xFFDD2A7B), Color(0xFFF58529)],
    (v) => _handle(v, 'instagram.com', 1, 30),
  ),
  const _Platform(
    'discord',
    'ديسكورد',
    'اسم المستخدم أو رابط دعوة',
    Icons.headset_mic_rounded,
    [Color(0xFF5865F2), Color(0xFF7983F5)],
    _discord,
  ),
];

/// بطاقة روابط التواصل في الملف الشخصي. لا تظهر للآخرين إن كانت فارغة
class SocialLinksCard extends StatefulWidget {
  const SocialLinksCard(
      {super.key, required this.uid, required this.editable});

  final String uid;
  final bool editable;

  @override
  State<SocialLinksCard> createState() => _SocialLinksCardState();
}

class _SocialLinksCardState extends State<SocialLinksCard> {
  late final DatabaseReference _ref =
      FirebaseDatabase.instance.ref('social_links/${widget.uid}');
  late final Stream<DatabaseEvent> _stream = _ref.onValue;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit(Map<String, String> links) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _LinksEditor(links: links),
    );
    if (result == null) return;
    _ref.set(result.isEmpty ? null : result).catchError((_) {
      messenger
          .showSnackBar(const SnackBar(content: Text('تعذر حفظ الروابط')));
    });
  }

  Future<void> _open(_Platform p, String value) async {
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

  Widget _button(_Platform p, String value) {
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
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    Icon(Icons.link_rounded,
                        size: 19, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('روابط التواصل',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w800)),
                    ),
                    if (widget.editable)
                      IconButton(
                        tooltip: 'تعديل الروابط',
                        icon: Icon(
                          links.isEmpty
                              ? Icons.add_circle_outline_rounded
                              : Icons.edit_rounded,
                          size: 19,
                          color: theme.hintColor,
                        ),
                        onPressed: () => _edit(links),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              if (links.isEmpty)
                Text('أضف حساباتك على تيك توك وإنستغرام وديسكورد',
                    style: TextStyle(fontSize: 13, color: theme.hintColor))
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final p in _platforms)
                      if (links[p.id] != null) _button(p, links[p.id]!),
                  ],
                ),
            ],
          ),
        ),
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
          for (final p in _platforms) {
            final raw = v[p.id];
            // نعيد الفحص عند العرض أيضاً ولا نثق بما في القاعدة
            final clean = raw is String ? p.parse(raw) : null;
            if (clean != null) links[p.id] = clean;
          }
        }
        final visible = snap.hasData && (links.isNotEmpty || widget.editable);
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

/// ورقة إضافة الروابط وتعديلها وحذفها. ترك الحقل فارغاً يحذف الرابط
class _LinksEditor extends StatefulWidget {
  const _LinksEditor({required this.links});

  final Map<String, String> links;

  @override
  State<_LinksEditor> createState() => _LinksEditorState();
}

class _LinksEditorState extends State<_LinksEditor> {
  late final Map<String, TextEditingController> _fields = {
    for (final p in _platforms)
      p.id: TextEditingController(text: widget.links[p.id] ?? ''),
  };
  final Set<String> _invalid = {};

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final result = <String, String>{};
    final invalid = <String>{};
    for (final p in _platforms) {
      final text = _fields[p.id]!.text.trim();
      if (text.isEmpty) continue;
      final clean = p.parse(text);
      if (clean == null) {
        invalid.add(p.id);
      } else {
        result[p.id] = clean;
      }
    }
    if (invalid.isEmpty) {
      Navigator.pop(context, result);
      return;
    }
    setState(() {
      _invalid
        ..clear()
        ..addAll(invalid);
    });
  }

  Widget _field(_Platform p) {
    final controller = _fields[p.id]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: (_) => setState(() => _invalid.remove(p.id)),
        decoration: InputDecoration(
          labelText: p.label,
          hintText: p.hint,
          errorText: _invalid.contains(p.id) ? 'معرّف أو رابط غير صالح' : null,
          prefixIcon: Icon(p.icon, color: p.colors.length > 2 ? p.colors[1] : null),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => setState(() {
                    controller.clear();
                    _invalid.remove(p.id);
                  }),
                ),
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('روابط التواصل',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                for (final p in _platforms) _field(p),
                const SizedBox(height: 4),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('حفظ'),
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
