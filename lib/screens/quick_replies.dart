import '../chat_api/quick_replies_api.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

/// أقصى عدد للردود السريعة لكل مستخدم
const int kMaxQuickReplies = 30;

/// أقصى طول للعبارة الواحدة
const int kMaxQuickReplyLength = 500;

/// الردود السريعة محفوظة على الخادم لكل مستخدم. نعيد التحميل عند كل تغيير
final ValueNotifier<int> quickRepliesVersion = ValueNotifier<int>(0);
int _cachedFor = -1;
Future<List<Map<String, dynamic>>?>? _cached;
Future<List<Map<String, dynamic>>?> quickRepliesFuture() {
  if (_cached == null || _cachedFor != quickRepliesVersion.value) {
    _cachedFor = quickRepliesVersion.value;
    _cached = fetchQuickReplies();
  }
  return _cached!;
}


class QuickReply {
  final String id;
  final String text;
  final int time;

  const QuickReply({required this.id, required this.text, required this.time});
}

/// يحوّل ردود الخادم إلى قائمة مرتبة حسب وقت الإضافة
List<QuickReply> quickRepliesFrom(Object? v) {
  if (v is! List) return <QuickReply>[];
  final out = <QuickReply>[];
  for (final e in v) {
    if (e is Map && e['text'] is String) {
      final t = (e['text'] as String).trim();
      if (t.isEmpty) continue;
      out.add(QuickReply(
        id: '${e['id']}',
        text: t,
        time: e['time'] is num ? (e['time'] as num).toInt() : 0,
      ));
    }
  }
  out.sort((a, b) => a.time.compareTo(b.time));
  return out;
}

/// يحفظ عبارة جديدة أو يعدّل نص عبارة موجودة عبر الخادم. يعيد false عند الفشل أو تجاوز الحد
Future<bool> saveQuickReply(String uid, String text, {String? id}) async {
  final t = text.trim();
  if (uid.isEmpty || t.isEmpty || t.length > kMaxQuickReplyLength) return false;
  final ok = await saveQuickReplyApi(t, id: id);
  quickRepliesVersion.value++;
  return ok;
}

Future<void> deleteQuickReply(String uid, String id) async {
  await deleteQuickReplyApi(id);
  quickRepliesVersion.value++;
}

/// يدرج العبارة في حقل الكتابة عند مؤشر الكتابة (أو في النهاية)، ثم يعيد المؤشر بعدها
void insertQuickReply(TextEditingController c, String phrase) {
  final t = c.text;
  final sel = c.selection;
  int clampIdx(int v) => v < 0 ? 0 : (v > t.length ? t.length : v);
  final start = sel.isValid ? clampIdx(sel.start) : t.length;
  final end = sel.isValid ? clampIdx(sel.end) : t.length;
  final next = t.replaceRange(start, end, phrase);
  c.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: start + phrase.length),
  );
}

/// زر الردود السريعة في شريط الكتابة
class QuickRepliesButton extends StatelessWidget {
  final VoidCallback onPressed;

  const QuickRepliesButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'ردود سريعة',
      color: Colors.white70,
      icon: const Icon(Icons.bolt_rounded),
      onPressed: onPressed,
    );
  }
}

/// يفتح ورقة الردود السريعة. تعيد العبارة المختارة، أو null عند الإغلاق.
/// [currentDraft] نص الكتابة الحالي ليُحفظ كعبارة جديدة بضغطة واحدة.
Future<String?> showQuickRepliesSheet(
  BuildContext context, {
  required String uid,
  String currentDraft = '',
}) {
  quickRepliesVersion.value++;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _QuickRepliesSheet(uid: uid, currentDraft: currentDraft),
  );
}

class _QuickRepliesSheet extends StatelessWidget {
  final String uid;
  final String currentDraft;

  const _QuickRepliesSheet({required this.uid, required this.currentDraft});

  Future<void> _addOrEdit(
    BuildContext context,
    List<QuickReply> list, {
    QuickReply? editing,
  }) async {
    if (editing == null && list.length >= kMaxQuickReplies) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('وصلت للحد الأقصى ($kMaxQuickReplies عبارة)'),
      ));
      return;
    }
    final initial = editing?.text ?? (editing == null ? currentDraft.trim() : '');
    final text = await _editDialog(
      context,
      title: editing == null ? 'عبارة سريعة جديدة' : 'تعديل العبارة',
      initial: initial,
    );
    if (text == null || text.trim().isEmpty) return;
    final ok = await saveQuickReply(uid, text, id: editing?.id);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تعذّر الحفظ، حاول مرة أخرى'),
      ));
    }
  }

  Future<void> _confirmDelete(BuildContext context, QuickReply r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('حذف العبارة؟'),
        content: Text(
          r.text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) await deleteQuickReply(uid, r.id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = Theme.of(context).hintColor;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cardColor =
        dark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.04);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ValueListenableBuilder<int>(
        valueListenable: quickRepliesVersion,
        builder: (ctx, _, __) => FutureBuilder<List<Map<String, dynamic>>?>(
        future: quickRepliesFuture(),
        builder: (ctx, snap) {
          final list = quickRepliesFrom(snap.data);
          return Column(
            children: [
              // مقبض السحب
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: hint.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الردود السريعة',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'اضغط على العبارة لإدراجها في الرسالة',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${list.length}/$kMaxQuickReplies',
                      style: TextStyle(fontSize: 12, color: hint),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('إضافة'),
                      onPressed: () => _addOrEdit(context, list),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: !snap.hasData
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                        ? Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.bolt_rounded,
                                      size: 44, color: hint),
                                  const SizedBox(height: 12),
                                  Text(
                                    'احفظ العبارات التي تكررها لتُدرجها بضغطة واحدة',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: hint, fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scroll,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final r = list[i];
                              return Material(
                                color: cardColor,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => Navigator.pop(context, r.text),
                                  child: Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 14, end: 4, top: 6, bottom: 6),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            r.text,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'تعديل',
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: Icon(
                                              Icons.edit_outlined,
                                              size: 20,
                                              color: scheme.primary),
                                          onPressed: () => _addOrEdit(
                                              context, list,
                                              editing: r),
                                        ),
                                        IconButton(
                                          tooltip: 'حذف',
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 20,
                                              color: Color(0xFFFF6B6B)),
                                          onPressed: () =>
                                              _confirmDelete(context, r),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }
}

/// نافذة إضافة أو تعديل عبارة. تعيد النص أو null عند الإلغاء
Future<String?> _editDialog(
  BuildContext context, {
  required String title,
  required String initial,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 5,
        minLines: 1,
        maxLength: kMaxQuickReplyLength,
        textDirection: TextDirection.rtl,
        decoration: InputDecoration(
          hintText: 'اكتب العبارة...',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}
