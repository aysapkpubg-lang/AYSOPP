import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'premium_send_effect.dart';
import '../chat_api/bubble_api.dart';

/// شاشة تأثير الإرسال: يفعّله المستخدم أو يعطّله لرسائله.
/// الافتراضي مفعّل، ويُكتب false فقط عند التعطيل (users/<uid>/sendEffect).
/// الإعداد يخص مرسل الرسالة، فيراه الجميع كما يختاره صاحبه.
class SendEffectScreen extends StatelessWidget {
  const SendEffectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = currentUserId()!;
    final ref = FirebaseDatabase.instance.ref('users/$uid/sendEffect');
    final grantsRef = FirebaseDatabase.instance.ref('user_luxury_bubbles/$uid');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تأثير الإرسال')),
        body: StreamBuilder<DatabaseEvent>(
          stream: grantsRef.onSaved,
          builder: (context, gSnap) {
            // متاح فقط لمن منحه المشرف فقاعة بتأثير إرسال (المصرية أو الثلجية)
            final g = gSnap.data?.snapshot.value;
            final premium =
                g is Map && (g['egyptian'] == true || g['icy'] == true);

            return StreamBuilder<DatabaseEvent>(
              stream: ref.onSaved,
              builder: (context, snap) {
                // غير المفعّل هو القيمة false فقط؛ أي شيء آخر يعني مفعّل
                final on = snap.data?.snapshot.value != false;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'تأثير ذهبي يظهر عند إرسال رسالتك، ويراه جميع المشاركين في المحادثة.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                    Card(
                      child: SwitchListTile(
                        title: const Text(
                          'تفعيل تأثير الإرسال',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          premium
                              ? 'ومضة ذهبية وشرارات حول رسالتك'
                              : 'متاح لمن منحه المشرف فقاعة بتأثير إرسال',
                          style: const TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        value: on,
                        onChanged: !premium
                            ? null
                            : (v) async {
                                try {
                                  await setSendEffectOnServer(v);
                                  if (v) {
                                    await ref.remove();
                                  } else {
                                    await ref.set(false);
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('تعذر الحفظ: $e')),
                                    );
                                  }
                                }
                              },
                      ),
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
