import 'package:flutter/material.dart';

/// لون اسم يمنحه المشرف فقط.
/// المنح: user_name_colors/<uid>/<معرّف اللون> = true (يكتبه المشرف وحده).
/// لإضافة لون: أضف عنصراً هنا ثم امنحه للمستخدم من لوحة التحكم.
class NameColorInfo {
  final String id;
  final String name;
  final String description;
  final Color color;

  const NameColorInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.color,
  });
}

const List<NameColorInfo> nameColors = [
  NameColorInfo(
    id: 'yellow',
    name: 'أصفر',
    description: 'يظهر اسمك باللون الأصفر في كل مكان',
    color: Color(0xFFFFD54F),
  ),
];

/// اللون المطبّق لمعرّف لون. الاستحقاق (هل منحه المشرف) يُفحص قبل الوصول هنا.
Color? nameColorFor(String? id) {
  if (id == null) return null;
  for (final c in nameColors) {
    if (c.id == id) return c.color;
  }
  return null;
}
