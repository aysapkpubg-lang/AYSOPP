import 'package:flutter/material.dart';

/// تصنيفات الجروبات. يختار المالك تصنيفاً واحداً عند إنشاء الجروب، ولا يُغيَّر بعدها
class GroupCategory {
  final String id;
  final String label;
  final IconData icon;

  const GroupCategory(this.id, this.label, this.icon);
}

const List<GroupCategory> kGroupCategories = [
  GroupCategory('games', 'الألعاب', Icons.sports_esports_rounded),
  GroupCategory('study', 'الدراسة', Icons.menu_book_rounded),
  GroupCategory('entertainment', 'الترفيه', Icons.movie_filter_rounded),
  GroupCategory('sports', 'الرياضة', Icons.sports_soccer_rounded),
  GroupCategory('tech', 'التقنية', Icons.computer_rounded),
  GroupCategory('business', 'الأعمال', Icons.work_rounded),
  GroupCategory('other', 'أخرى', Icons.apps_rounded),
];

/// التصنيف الافتراضي للجروبات القديمة التي لا تحمل تصنيفاً
const String kDefaultCategory = 'other';

/// هل هذا المعرّف تصنيف معروف؟
bool isKnownCategory(String id) => kGroupCategories.any((c) => c.id == id);

/// اسم التصنيف للعرض، ويعود إلى «أخرى» لأي معرّف غير معروف
String categoryLabel(String? id) {
  for (final c in kGroupCategories) {
    if (c.id == id) return c.label;
  }
  return 'أخرى';
}

/// اختيار التصنيف بشكل شرائح. يُستخدم عند إنشاء الجروب فقط
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('تصنيف الجروب', style: TextStyle(fontSize: 13)),
        const SizedBox(height: 4),
        const Text(
          'يُختار مرة واحدة فقط عند الإنشاء ولا يمكن تغييره لاحقاً',
          style: TextStyle(fontSize: 11, color: Colors.white54),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in kGroupCategories)
              ChoiceChip(
                avatar: Icon(c.icon, size: 16),
                label: Text(c.label),
                selected: selected == c.id,
                onSelected: (_) => onChanged(c.id),
              ),
          ],
        ),
      ],
    );
  }
}
