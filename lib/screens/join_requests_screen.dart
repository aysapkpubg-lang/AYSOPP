import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import '../chat_api/groups_api.dart';
import 'groups.dart';
import 'profile_widgets.dart';
import 'user_profile_screen.dart';
import 'user_widgets.dart';
import 'verified_badge.dart';

/// طلبات الانضمام لجروب خاص: يراها المالك والمشرفون فقط
class JoinRequestsScreen extends StatefulWidget {
  final String groupId;
  const JoinRequestsScreen({super.key, required this.groupId});

  @override
  State<JoinRequestsScreen> createState() => _JoinRequestsScreenState();
}

class _JoinRequestsScreenState extends State<JoinRequestsScreen> {
  late Future<List<Map<String, dynamic>>?> _future = fetchJoinRequestsOnServer(widget.groupId);

  void _reload() {
    setState(() => _future = fetchJoinRequestsOnServer(widget.groupId));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('طلبات الانضمام')),
        body: FutureBuilder<List<Map<String, dynamic>>?>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = snap.data;
            if (rows == null) {
              return Center(
                child: TextButton(onPressed: _reload, child: const Text('تعذر التحميل، أعد المحاولة')),
              );
            }
            final requests = rows.map((r) {
              final created = DateTime.tryParse('${r['created_at']}');
              return MapEntry(r['user_uid'] as String, created?.millisecondsSinceEpoch ?? 0);
            }).toList();
            requests.sort((x, y) => y.value.compareTo(x.value));
            if (requests.isEmpty) return const _EmptyRequests();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: requests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _RequestCard(
                key: ValueKey(requests[i].key),
                groupId: widget.groupId,
                uid: requests[i].key,
                requestedAt: requests[i].value,
                onChanged: _reload,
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
  final VoidCallback onChanged;

  const _RequestCard({
    super.key,
    required this.groupId,
    required this.uid,
    required this.requestedAt,
    required this.onChanged,
  });

  Future<void> _act(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      onChanged();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تنفيذ الإجراء: ${e}')),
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
