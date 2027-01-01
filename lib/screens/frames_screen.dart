import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';

import 'engraved_avatar_frame.dart';
import 'icy_avatar_frame.dart';
import 'nature_avatar_frame.dart';
import 'neon_orbit_avatar_frame.dart';
import 'pharaonic_avatar_frame.dart';
import 'platinum_avatar_frame.dart';

/// إطارات صورة الحساب. المفتاح هو القيمة المحفوظة في user_avatar_frame/{uid}.
/// كل إطار يُمنح من المشرف فقط: user_frame_grants/{uid}/{id} = true.
class _FrameInfo {
  final String id;
  final String name;
  final Widget Function(Widget child, double size) build;

  const _FrameInfo({
    required this.id,
    required this.name,
    required this.build,
  });
}

final List<_FrameInfo> _frames = [
  _FrameInfo(
    id: 'pharaonic',
    name: 'إطار فرعوني',
    build: (c, s) => PharaonicAvatarFrame(size: s, child: c),
  ),
  _FrameInfo(
    id: 'neon_orbit',
    name: 'إطار النيون المداري',
    build: (c, s) => NeonOrbitAvatarFrame(size: s, child: c),
  ),
  _FrameInfo(
    id: 'nature',
    name: 'إطار الطبيعة',
    build: (c, s) => NatureAvatarFrame(size: s, child: c),
  ),
  _FrameInfo(
    id: 'icy',
    name: 'إطار الصقيع',
    build: (c, s) => IcyAvatarFrame(size: s, child: c),
  ),
  _FrameInfo(
    id: 'platinum',
    name: 'إطار بلاتين',
    build: (c, s) => PlatinumAvatarFrame(size: s, child: c),
  ),
  _FrameInfo(
    id: 'engraved',
    name: 'إطار برونزي منقوش',
    build: (c, s) => EngravedAvatarFrame(size: s, child: c),
  ),
];

Widget _placeholderAvatar() => const CircleAvatar(
      backgroundColor: Color(0xFFB0BEC5),
      child: Icon(Icons.person, color: Colors.white),
    );

class FramesScreen extends StatelessWidget {
  const FramesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = currentUserId()!;
    final grantsRef = FirebaseDatabase.instance.ref('user_frame_grants/$uid');
    final frameRef = FirebaseDatabase.instance.ref('user_avatar_frame/$uid');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إطارات الصورة')),
        body: StreamBuilder<DatabaseEvent>(
          stream: grantsRef.onSaved,
          builder: (context, gSnap) {
            // الإطارات الممنوحة من المشرف لهذا الحساب
            final g = gSnap.data?.snapshot.value;
            bool granted(String id) => g is Map && g[id] == true;

            return StreamBuilder<DatabaseEvent>(
              stream: frameRef.onSaved,
              builder: (context, fSnap) {
                final active = fSnap.data?.snapshot.value as String?;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'اختر إطار صورة حسابك. يمكن تفعيل إطار واحد فقط. الإطارات يمنحها المشرف.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                    for (final f in _frames)
                      _FrameCard(
                        name: f.name,
                        isActive: active == f.id,
                        locked: !granted(f.id),
                        lockedLabel: 'يمنحه المشرف',
                        preview: f.build(_placeholderAvatar(), 72),
                        onTap: () {
                          if (!granted(f.id)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('هذا الإطار يمنحه المشرف فقط'),
                              ),
                            );
                            return;
                          }
                          _previewFrame(
                            context,
                            f,
                            isActive: active == f.id,
                            frameRef: frameRef,
                          );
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

/// معاينة الإطار قبل تطبيقه: تظهر في نافذة سفلية مع زري "تطبيق" و"إلغاء"
Future<void> _previewFrame(
  BuildContext context,
  _FrameInfo frame, {
  required bool isActive,
  required DatabaseReference frameRef,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                frame.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              const SizedBox(height: 24),
              frame.build(_placeholderAvatar(), 140),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('تطبيق'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    if (isActive) {
      await frameRef.remove();
    } else {
      await frameRef.set(frame.id);
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تغيير الإطار: $e')),
      );
    }
  }
}

class _FrameCard extends StatelessWidget {
  final String name;
  final bool isActive;
  final bool locked;
  final String lockedLabel;
  final Widget preview;
  final VoidCallback onTap;

  const _FrameCard({
    required this.name,
    required this.isActive,
    required this.preview,
    required this.onTap,
    this.locked = false,
    this.lockedLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isActive ? BorderSide(color: primary, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Opacity(opacity: locked ? 0.55 : 1, child: preview),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    if (locked) ...[
                      const SizedBox(height: 4),
                      Text(
                        lockedLabel,
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                locked
                    ? Icons.lock_rounded
                    : (isActive
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined),
                color: isActive && !locked ? primary : Colors.grey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
