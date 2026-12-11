import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'message_requests.dart';

// شاشة طلبات المراسلة: قبول أو رفض الرسائل الواردة من غير المتابَعين
class MessageRequestsScreen extends StatelessWidget {
  const MessageRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات المراسلة')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: watchIncomingRequests(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('تعذر تحميل الطلبات'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final requests = snap.data!;
          if (requests.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mark_chat_unread_outlined,
                      size: 56, color: cs.onSurfaceVariant),
                  const SizedBox(height: 12),
                  Text('لا توجد طلبات مراسلة',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: requests.length,
            itemBuilder: (context, i) => _RequestCard(
              senderUid: '${requests[i]['senderUid']}',
              chatId: '${requests[i]['chatId'] ?? ''}',
            ),
          );
        },
      ),
    );
  }
}

class _RequestCard extends StatefulWidget {
  final String senderUid;
  final String chatId;
  const _RequestCard({required this.senderUid, required this.chatId});

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  String _name = 'مستخدم';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    try {
      final snap = await FirebaseDatabase.instance
          .ref('users/${widget.senderUid}/name')
          .get();
      final v = snap.value;
      if (mounted && v is String && v.trim().isNotEmpty) {
        setState(() => _name = v.trim());
      }
    } catch (_) {}
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await acceptMessageRequest(widget.chatId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم قبول الطلب، ستظهر المحادثة في قائمتك')));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    setState(() => _busy = true);
    try {
      await rejectMessageRequest(widget.chatId);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: cs.primaryContainer,
                  child: Text(_name.characters.first,
                      style: TextStyle(color: cs.onPrimaryContainer)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('يرغب في مراسلتك',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _reject,
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('رفض'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _accept,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('قبول'),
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
