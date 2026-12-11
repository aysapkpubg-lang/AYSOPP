import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'profile_widgets.dart';

/// الحد الأقصى لأحرف السيرة الذاتية
const int kMaxBioLength = 300;

/// بطاقة السيرة الذاتية في الملف الشخصي، محفوظة في users/<uid>/bio = {text, align}
class BioCard extends StatefulWidget {
  const BioCard({super.key, required this.uid, required this.editable});

  final String uid;
  final bool editable;

  @override
  State<BioCard> createState() => _BioCardState();
}

class _BioCardState extends State<BioCard> {
  late final DatabaseReference _ref =
      FirebaseDatabase.instance.ref('users/${widget.uid}/bio');
  late final Stream<DatabaseEvent> _stream = _ref.onValue;

  Future<void> _edit(String text, bool centered) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showModalBottomSheet<({String text, bool centered})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _BioEditor(text: text, centered: centered),
    );
    if (result == null) return;
    // دون انتظار رد السيرفر: البطاقة تتحدث محلياً فوراً
    _ref
        .set(result.text.isEmpty
            ? null
            : {
                'text': result.text,
                'align': result.centered ? 'center' : 'start',
              })
        .catchError((_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('تعذر حفظ السيرة الذاتية')));
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _stream,
      builder: (context, snap) {
        final v = snap.data?.snapshot.value;
        final text = v is Map ? '${v['text'] ?? ''}'.trim() : '';
        final centered = v is Map && v['align'] == 'center';
        // لا تظهر أثناء التحميل، ولا للآخرين إن كانت فارغة
        final visible = snap.hasData && (text.isNotEmpty || widget.editable);
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible
              ? _card(context, text, centered)
              : const SizedBox(width: double.infinity),
        );
      },
    );
  }

  Widget _card(BuildContext context, String text, bool centered) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      decoration: profileCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.editable ? () => _edit(text, centered) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.badge_outlined,
                        size: 19, color: scheme.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'السيرة الذاتية',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (widget.editable)
                      Icon(
                        text.isEmpty
                            ? Icons.add_circle_outline_rounded
                            : Icons.edit_rounded,
                        size: 19,
                        color: theme.hintColor,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  text.isEmpty ? 'أضف نبذة قصيرة تعرّف بك' : text,
                  textAlign: centered ? TextAlign.center : TextAlign.start,
                  textDirection: _directionOf(text),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.7,
                    color: text.isEmpty ? theme.hintColor : null,
                  ),
                ),
              ],
            ),
          ),
        ),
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

/// ورقة تعديل السيرة: النص ومحاذاة العرض
class _BioEditor extends StatefulWidget {
  const _BioEditor({required this.text, required this.centered});

  final String text;
  final bool centered;

  @override
  State<_BioEditor> createState() => _BioEditorState();
}

class _BioEditorState extends State<_BioEditor> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.text);
  late bool _centered = widget.centered;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // يقلّص الأسطر الفارغة المتتالية حتى لا تطول البطاقة بلا فائدة
  String get _clean =>
      _controller.text.trim().replaceAll(RegExp(r'\n{3,}'), '\n\n');

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'تعديل السيرة الذاتية',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: 4,
                  maxLines: 7,
                  maxLength: kMaxBioLength,
                  textAlign: _centered ? TextAlign.center : TextAlign.start,
                  decoration: InputDecoration(
                    hintText: 'اكتب نبذة عنك...',
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.format_align_right_rounded),
                      label: Text('محاذاة عادية'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.format_align_center_rounded),
                      label: Text('توسيط'),
                    ),
                  ],
                  selected: {_centered},
                  onSelectionChanged: (s) =>
                      setState(() => _centered = s.first),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('حفظ'),
                  onPressed: () => Navigator.pop(
                      context, (text: _clean, centered: _centered)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
