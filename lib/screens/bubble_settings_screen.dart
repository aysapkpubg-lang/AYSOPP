import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import '../data/local_store.dart';
import 'package:flutter/material.dart';
import 'bubble_styles.dart';
import 'verified_bubble.dart';
import '../chat_api/bubble_api.dart';

/// مظهر فقاعة متاح للمستخدم.
/// لإضافة مظهر جديد: أضف عنصراً هنا، وأضف تصميمه في bubble_styles.dart،
/// وأضف معرّفه إلى قاعدة user_bubble_style في Firebase.
class BubbleStyleInfo {
  final String id;
  final String name;
  final String description;
  final Widget Function() previewBuilder;
  // true: متاحة تلقائياً للحسابات الموثقة فقط
  final bool verifiedOnly;

  const BubbleStyleInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.previewBuilder,
    this.verifiedOnly = false,
  });
}

const Text _demoText = Text('مرحباً، كيف حالك؟');

// الفقاعات العادية المتاحة للجميع
final List<BubbleStyleInfo> bubbleStyles = [
  BubbleStyleInfo(
    id: 'glass_violet',
    name: 'بنفسجي لامع',
    description: 'بنفسجي فاتح مع شرارة ونجوم',
    previewBuilder: () => bubbleForStyle('glass_violet', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'cat_yellow',
    name: 'قطّة صفراء',
    description: 'أذنان وذيل ومخالب قطّة',
    previewBuilder: () => bubbleForStyle('cat_yellow', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'ribbed_grey',
    name: 'رمادي مضلّع',
    description: 'رمادي بخطوط عمودية ناعمة',
    previewBuilder: () => bubbleForStyle('ribbed_grey', _demoText)!,
  ),
];

// الفقاعات الفاخرة: تظهر للموثقين (فقاعة الموثق)، أو لمن منحه المشرف إياها
final List<BubbleStyleInfo> luxuryStyles = [
  BubbleStyleInfo(
    id: 'glass_check',
    name: 'أزرق زجاجي',
    description: 'أزرق لامع مع علامة صح مزدوجة',
    previewBuilder: () => bubbleForStyle('glass_check', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'glass_sky',
    name: 'سماوي لامع',
    description: 'سماوي زجاجي مع نجوم وشرارة',
    previewBuilder: () => bubbleForStyle('glass_sky', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'egyptian',
    name: 'فقاعة مصرية',
    description: 'إطار ذهبي بلازورد وفيروز وقرص شمس مجنّح',
    previewBuilder: () => bubbleForStyle('egyptian', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'royal_gold',
    name: 'فقاعة ملكية',
    description: 'أسود وذهبي مع زخارف راقية',
    previewBuilder: () => bubbleForStyle('royal_gold', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'chrome',
    name: 'فقاعة كروم',
    description: 'معدن فضي وانعكاسات لامعة',
    previewBuilder: () => bubbleForStyle('chrome', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'icy',
    name: 'فقاعة ثلجية',
    description: 'زجاج أزرق مغطى بالصقيع، وتأثير إرسال من اليمين إلى اليسار',
    previewBuilder: () => bubbleForStyle('icy', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'royal',
    name: 'فقاعة الموثق',
    description: 'تصميم كحلي بإطار ذهبي وانعكاس لامع',
    verifiedOnly: true,
    previewBuilder: () => const VerifiedBubble(
      child: Text('مرحباً، كيف حالك؟'),
    ),
  ),
  BubbleStyleInfo(
    id: 'gear',
    name: 'الفقاعة المتروسة',
    description: 'إطار معدني بتروس متحركة',
    previewBuilder: () => bubbleForStyle('gear', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'desert',
    name: 'فقاعة الصحراء',
    description: 'إطار رملي بصبار وصخور وحبيبات تتساقط',
    previewBuilder: () => bubbleForStyle('desert', _demoText)!,
  ),
  BubbleStyleInfo(
    id: 'water',
    name: 'فقاعة الماء',
    description: 'تموجات مائية وقطرات متناثرة',
    previewBuilder: () => bubbleForStyle('water', _demoText)!,
  ),
];

class BubbleSettingsScreen extends StatelessWidget {
  const BubbleSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = currentUserId()!;
    final ref = FirebaseDatabase.instance.ref('user_bubble_style/$uid');
    final verifiedRef = FirebaseDatabase.instance.ref('users/$uid');
    final grantsRef = FirebaseDatabase.instance.ref('user_luxury_bubbles/$uid');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('فقاعات دردشة')),
        body: StreamBuilder<DatabaseEvent>(
          stream: ref.onSaved,
          builder: (context, snapshot) {
            // المفتاح المحفوظ هو المظهر النشط الوحيد، فلا يمكن تفعيل أكثر من واحد
            final active = snapshot.data?.snapshot.value as String?;

            Widget card(BubbleStyleInfo style) => _BubbleStyleCard(
                  style: style,
                  isActive: active == style.id,
                  onToggle: (on) async {
                    try {
                      if (on) {
                        // الكتابة فوق القيمة القديمة تُلغي تفعيل المظهر السابق
                        // الخادم يتحقق من الإتاحة أولاً، ثم نكتب في Firebase للشاشات التي ما زالت تقرأ منها
                        final code = await setBubbleStyleOnServer(style.id);
                        if (code == 403) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('هذا النمط غير متاح لك')));
                          }
                          return;
                        }
                        await ref.set(style.id);
                      } else {
                        await setBubbleStyleOnServer(null);
                        await ref.remove();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('تعذر تغيير الفقاعة: $e')),
                        );
                      }
                    }
                  },
                );

            return StreamBuilder<DatabaseEvent>(
              stream: verifiedRef.onSaved,
              builder: (context, vSnap) {
                final userNode = vSnap.data?.snapshot.value;
                // الموثق بالأزرق أو بالذهبي (المدفوع) يعتبر موثقاً
                final isVerified = userNode is Map &&
                    (userNode['isVerified'] == true ||
                        userNode['goldVerified'] == true);

                return StreamBuilder<DatabaseEvent>(
                      stream: grantsRef.onSaved,
                      builder: (context, gSnap) {
                        // الفقاعات الفاخرة الممنوحة يدوياً لهذا الحساب
                        final granted = <String>{};
                        final gValue = gSnap.data?.snapshot.value;
                        if (gValue is Map) {
                          gValue.forEach((k, v) {
                            if (v == true) granted.add(k.toString());
                          });
                        }

                        // المتاح: الموثقة للموثقين، والممنوحة يدوياً من المشرف
                        final available = luxuryStyles
                            .where((s) =>
                                (s.verifiedOnly && isVerified) ||
                                granted.contains(s.id))
                            .toList();

                        return ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: Text(
                                'اختر مظهر فقاعات الدردشة. يمكن تفعيل مظهر واحد فقط في كل مرة.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ),
                            for (final style in bubbleStyles) card(style),
                            const Padding(
                              padding: EdgeInsets.only(top: 8, bottom: 10),
                              child: Text(
                                'الفقاعات الفاخرة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            if (available.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                  'لا توجد لديك فقاعات فاخرة',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              )
                            else
                              for (final style in available) card(style),
                          ],
                        );
                      },
                    );
              },
            );
          },
        ),
      ),
    );
  }
}

/// معاينة الفقاعة قبل تفعيلها: نافذة سفلية بزري "تطبيق" و"إلغاء".
/// عند إيقاف التفعيل لا حاجة للمعاينة، فيُنفَّذ مباشرة.
Future<void> _confirmBubble(
  BuildContext context,
  BubbleStyleInfo style,
  bool on,
  ValueChanged<bool> onToggle,
) async {
  if (!on) {
    onToggle(false);
    return;
  }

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
                style.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              const SizedBox(height: 8),
              Text(
                style.description,
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: style.previewBuilder(),
              ),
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

  if (confirmed == true) {
    onToggle(true);
  }
}

class _BubbleStyleCard extends StatelessWidget {
  final BubbleStyleInfo style;
  final bool isActive;
  final ValueChanged<bool> onToggle;

  const _BubbleStyleCard({
    required this.style,
    required this.isActive,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isActive
            ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: style.previewBuilder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        style.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        style.description,
                        style: const TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isActive,
                  onChanged: (on) =>
                      _confirmBubble(context, style, on, onToggle),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
