import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'word_filter.dart';

/// شاشة فلتر الكلمات المحظورة: يديرها مالك الجروب فقط
class GroupFilterScreen extends StatefulWidget {
  const GroupFilterScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupFilterScreen> createState() => _GroupFilterScreenState();
}

class _GroupFilterScreenState extends State<GroupFilterScreen> {
  final TextEditingController _wordC = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _enabled = false;
  String _action = WordFilter.actionMask;
  final List<String> _words = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _wordC.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = (await FirebaseDatabase.instance
              .ref('group_filters/${widget.groupId}')
              .get())
          .value;
      if (v is Map) {
        _enabled = v['enabled'] == true;
        _action = v['action'] == WordFilter.actionBlock
            ? WordFilter.actionBlock
            : WordFilter.actionMask;
        final w = v['words'];
        if (w is Map) _words.addAll(w.keys.map((k) => '$k'));
        _words.sort();
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _addWord() {
    final raw = _wordC.text;
    final error = WordFilter.validateWord(raw);
    if (error != null) {
      _snack(error);
      return;
    }
    final w = raw.trim();
    if (_words.contains(w)) {
      _snack('الكلمة موجودة في القائمة');
      return;
    }
    setState(() {
      _words.add(w);
      _words.sort();
      _wordC.clear();
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      // المالك وحده يكتب هذا الإعداد، والقواعد تتحقق من ذلك
      await FirebaseDatabase.instance.ref('group_filters/${widget.groupId}').set({
        'enabled': _enabled,
        'action': _action,
        'words': {for (final w in _words) w: true},
      });
      if (mounted) _snack('تم حفظ الفلتر');
    } on FirebaseException catch (e) {
      if (mounted) {
        _snack(e.code == 'permission-denied'
            ? 'لا تملك صلاحية تعديل الفلتر'
            : 'تعذر الحفظ: ${e.message ?? e.code}');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('فلتر الكلمات المحظورة'),
        actions: [
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('حفظ'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    'تُفحص رسائل الأعضاء بهذه القائمة قبل إرسالها. المالك والمشرفون لا تنطبق عليهم القائمة.',
                    style: TextStyle(height: 1.5),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل الفلتر'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                const SizedBox(height: 8),
                const Text('الإجراء عند وجود كلمة محظورة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('منع الإرسال'),
                  subtitle: const Text('لا تُرسل الرسالة ويظهر تنبيه للعضو'),
                  value: WordFilter.actionBlock,
                  groupValue: _action,
                  onChanged: (v) => setState(() => _action = v!),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('استبدال بنجوم'),
                  subtitle: const Text('تُرسل الرسالة والكلمة تظهر ***'),
                  value: WordFilter.actionMask,
                  groupValue: _action,
                  onChanged: (v) => setState(() => _action = v!),
                ),
                const SizedBox(height: 16),
                const Text('الكلمات المحظورة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _wordC,
                        textDirection: TextDirection.rtl,
                        onSubmitted: (_) => _addWord(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب كلمة ثم أضفها',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'إضافة',
                      onPressed: _addWord,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_words.isEmpty)
                  const Text('لا توجد كلمات بعد',
                      style: TextStyle(color: Colors.white54))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final w in _words)
                        InputChip(
                          label: Text(w),
                          onDeleted: () => setState(() => _words.remove(w)),
                        ),
                    ],
                  ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
