import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'social_actions.dart';
import 'chat_server_sync.dart';

// مسح السجل يخصّ حسابي فقط: أسجّل وقت المسح في chat_cleared/<me>/<chatId>
// فتُخفى الرسائل الأقدم منه عندي. لا يحذف شيئاً من عند الطرف الآخر.
Future<void> clearChatHistoryForMe(String chatId) {
  final me = currentUserId()!;
  syncChatClearToServer(chatId, me);
  return FirebaseDatabase.instance
      .ref('chat_cleared/$me/$chatId')
      .set(ServerValue.timestamp);
}

/// قائمة إجراءات المحادثة: كل إجراء مع شرح أثره، ولا ينفّذ شيئاً قبل التأكيد
Future<void> showChatActionsSheet(
  BuildContext context, {
  required String chatId,
  required String otherUid,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'إجراءات المحادثة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 14),
          _ActionCard(
            icon: Icons.cleaning_services_rounded,
            color: const Color(0xFF4FC3F7),
            title: 'مسح السجل',
            subtitle:
                'تختفي الرسائل الحالية عندك فقط. الطرف الآخر لا يتأثر.',
            onTap: () async {
              Navigator.pop(sheetCtx);
              final ok = await _confirmClear(context);
              if (ok != true) return;
              try {
                await clearChatHistoryForMe(chatId);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تعذر مسح السجل: $e')),
                  );
                }
              }
            },
          ),
          const SizedBox(height: 10),
          _ActionCard(
            icon: Icons.delete_forever_rounded,
            color: const Color(0xFFFF7A7A),
            title: 'حذف رسائلي نهائياً',
            subtitle:
                'تُحذف رسائلك من الخادم، وتبقى رسائل الطرف الآخر.',
            onTap: () {
              Navigator.pop(sheetCtx);
              confirmAndDeleteChat(context, otherUid);
            },
          ),
        ],
      ),
    ),
  );
}

/// نافذة التأكيد: توضح ما الذي سيحدث وما الذي لن يحدث قبل التنفيذ
Future<bool?> _confirmClear(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('مسح سجل المحادثة؟'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ImpactRow(
            icon: Icons.visibility_off_rounded,
            color: Color(0xFF4FC3F7),
            text: 'ستختفي كل الرسائل الحالية من هذه المحادثة عندك فقط.',
          ),
          SizedBox(height: 10),
          _ImpactRow(
            icon: Icons.people_alt_rounded,
            color: Colors.white70,
            text: 'رسائل الطرف الآخر لن تُحذف، وستبقى ظاهرة عنده.',
          ),
          SizedBox(height: 10),
          _ImpactRow(
            icon: Icons.schedule_rounded,
            color: Colors.white70,
            text:
                'الرسائل تبقى على الخادم وتُحذف تلقائياً بعد 71 ساعة كالمعتاد.',
          ),
          SizedBox(height: 10),
          _ImpactRow(
            icon: Icons.fiber_new_rounded,
            color: Colors.white70,
            text: 'الرسائل الجديدة بعد المسح ستظهر طبيعياً.',
          ),
          SizedBox(height: 10),
          _ImpactRow(
            icon: Icons.warning_amber_rounded,
            color: Color(0xFFFFB74D),
            text: 'لا يمكن التراجع عن المسح من داخل التطبيق.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('مسح السجل'),
        ),
      ],
    ),
  );
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white.withValues(alpha: 0.05),
            border: Border.all(color: const Color(0x1FFFFFFF)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: color.withValues(alpha: 0.15),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: color),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white60, height: 1.4),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImpactRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _ImpactRow({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 13, height: 1.45)),
        ),
      ],
    );
  }
}
