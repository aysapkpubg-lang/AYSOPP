import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'groups.dart';
import 'profile_widgets.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// طلبات الانضمام لجروب خاص: يراها المالك والمشرفون فقط
class JoinRequestsScreen extends StatelessWidget {
  final String groupId;

  const JoinRequestsScreen({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseDatabase.instance.ref('join_requests/$groupId');
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('طلبات الانضمام')),
        body: StreamBuilder<DatabaseEvent>(
          stream: ref.onSaved,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final raw = snap.data!.snapshot.value;
            final requests = <MapEntry<String, int>>[];
            if (raw is Map) {
              for (final e in raw.entries) {
                final v = e.value is Map ? e.value as Map : const {};
                final t = v['requestedAt'];
                requests.add(MapEntry(e.key as String, t is int ? t : 0));
              }
            }
            // الأحدث أولاً
            requests.sort((a, b) => b.value.compareTo(a.value));

            if (requests.isEmpty) return const _EmptyRequests();

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: requests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _RequestCard(
                key: ValueKey(requests[i].key),
                groupId: groupId,
                uid: requests[i].key,
                requestedAt: requests[i].value,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final String groupId;
  final String uid;
  final int requestedAt;

  const _RequestCard({
    super.key,
    required this.groupId,
    required this.uid,
    required this.requestedAt,
  });

  Future<void> _act(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on FirebaseException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تنفيذ الإجراء: ${e.message ?? e.code}')),
      );
    }
  }

  String _formatTime(int ms) {
    if (ms == 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day}/${d.month}/${d.year}  $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return UserLive(
      uid: uid,
      builder: (context, u) => Container(
        decoration: profileCardDecoration(context),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openUserProfile(context, uid),
              child: Row(
                children: [
                  UserAvatar(user: u, radius: 24, openProfileOnTap: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NameWithBadge(
                          name: u.shownName,
                          verified: u.verified, goldVerified: u.goldVerified,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        UsernameText(username: u.username),
                      ],
                    ),
                  ),
                  Text(
                    _formatTime(requestedAt),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => _act(
                      context,
                      () => rejectJoinRequest(groupId, uid),
                    ),
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('رفض'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => _act(
                      context,
                      () => approveJoinRequest(groupId, uid),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('قبول'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inbox_rounded,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          const Text('لا توجد طلبات انضمام معلقة'),
        ],
      ),
    );
  }
}
