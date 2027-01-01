import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:flutter/material.dart';

import 'chat_text_scale.dart';

/// شاشة حجم الخط: معاينة مباشرة للخيار المختار، ثم حفظه ليُطبَّق على المحادثات
class ChatTextSizeScreen extends StatefulWidget {
  const ChatTextSizeScreen({super.key});

  @override
  State<ChatTextSizeScreen> createState() => _ChatTextSizeScreenState();
}

class _ChatTextSizeScreenState extends State<ChatTextSizeScreen> {
  final String _uid = currentUserId()!;
  late String _selectedId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedId = _idFor(ChatTextScale.scale.value);
  }

  // أقرب خيار للقيمة الحالية (القيمة المحفوظة قد تكون بين الخيارات)
  String _idFor(double v) {
    var best = ChatTextScale.options.first;
    for (final o in ChatTextScale.options) {
      if ((o.value - v).abs() < (best.value - v).abs()) best = o;
    }
    return best.id;
  }

  double get _selectedValue =>
      ChatTextScale.options.firstWhere((o) => o.id == _selectedId).value;

  bool get _changed => _idFor(ChatTextScale.scale.value) != _selectedId;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ChatTextScale.save(_uid, _selectedValue);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ حجم الخط')),
      );
      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر الحفظ: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حجم الخط')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text(
            'معاينة',
            style: TextStyle(fontSize: 13, color: Colors.white60),
          ),
          const SizedBox(height: 8),
          _Preview(scale: _selectedValue),
          const SizedBox(height: 22),
          const Text(
            'اختر الحجم',
            style: TextStyle(fontSize: 13, color: Colors.white60),
          ),
          const SizedBox(height: 8),
          for (final o in ChatTextScale.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SizeOption(
                label: o.label,
                scale: o.value,
                selected: o.id == _selectedId,
                onTap: () => setState(() => _selectedId = o.id),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: (_saving || !_changed) ? null : _save,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('حفظ الاختيار'),
          ),
        ],
      ),
    );
  }
}

/// معاينة محادثة قصيرة بالحجم المختار، بفقاعتين واردة وصادرة
class _Preview extends StatelessWidget {
  final double scale;

  const _Preview({required this.scale});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C1B36), Color(0xFF050A16)],
        ),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: MediaQuery(
        data: mq.copyWith(
          textScaler: TextScaler.linear(mq.textScaler.scale(1.0) * scale),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bubble(text: 'مرحباً، كيف حالك اليوم؟', mine: false),
            SizedBox(height: 10),
            _Bubble(text: 'بخير والحمد لله، وأنت؟', mine: true),
            SizedBox(height: 10),
            _Bubble(text: 'تمام، شكراً لسؤالك!', mine: false),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final bool mine;

  const _Bubble({required this.text, required this.mine});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: mine ? const Color(0xFF2A6BFF) : const Color(0xFF132544),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, color: Colors.white),
        ),
      ),
    );
  }
}

class _SizeOption extends StatelessWidget {
  final String label;
  final double scale;
  final bool selected;
  final VoidCallback onTap;

  const _SizeOption({
    required this.label,
    required this.scale,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = selected ? const Color(0xFF4FC3F7) : Colors.white38;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withValues(alpha: selected ? 0.08 : 0.03),
          border: Border.all(color: accent, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: accent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${(scale * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }
}
