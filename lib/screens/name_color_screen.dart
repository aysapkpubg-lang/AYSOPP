import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'name_colors.dart';

/// شاشة لون الاسم: الألوان التي لم يمنحها المشرف تُعرض مقفلة.
class NameColorScreen extends StatelessWidget {
  const NameColorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = currentUserId()!;
    final colorRef = FirebaseDatabase.instance.ref('users/$uid/nameColor');
    final grantsRef = FirebaseDatabase.instance.ref('user_name_colors/$uid');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('لون الاسم')),
        body: StreamBuilder<DatabaseEvent>(
          stream: colorRef.onSaved,
          builder: (context, cSnap) {
            final active = cSnap.data?.snapshot.value as String?;

            return StreamBuilder<DatabaseEvent>(
              stream: grantsRef.onSaved,
              builder: (context, gSnap) {
                // الألوان الممنوحة من المشرف لهذا الحساب
                final granted = <String>{};
                final gValue = gSnap.data?.snapshot.value;
                if (gValue is Map) {
                  gValue.forEach((k, v) {
                    if (v == true) granted.add(k.toString());
                  });
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'اختر لون اسمك. يظهر اللون لكل من يراك في المحادثات والجروبات.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                    for (final c in nameColors)
                      _NameColorCard(
                        info: c,
                        locked: !granted.contains(c.id),
                        isActive: active == c.id && granted.contains(c.id),
                        onToggle: (on) async {
                          try {
                            if (on) {
                              await colorRef.set(c.id);
                            } else {
                              await colorRef.remove();
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('تعذر تغيير لون الاسم: $e')),
                              );
                            }
                          }
                        },
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _NameColorCard extends StatelessWidget {
  final NameColorInfo info;
  final bool locked;
  final bool isActive;
  final ValueChanged<bool> onToggle;

  const _NameColorCard({
    required this.info,
    required this.locked,
    required this.isActive,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isActive ? BorderSide(color: primary, width: 2) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'اسمي بهذا اللون',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: info.color,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                CircleAvatar(radius: 8, backgroundColor: info.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        locked
                            ? 'يمنحه المشرف فقط'
                            : info.description,
                        style: const TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                if (locked)
                  const Icon(Icons.lock_rounded, color: Colors.grey)
                else
                  Switch(
                    value: isActive,
                    onChanged: onToggle,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
