import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

/// بيانات الباقات. الأدمن يمنح الباقة، والتطبيق يعرضها فقط.
class _TierInfo {
  final int level;
  final String name;
  final List<String> looks;
  final List<String> features;

  const _TierInfo({
    required this.level,
    required this.name,
    required this.looks,
    required this.features,
  });
}

const List<_TierInfo> _tiers = [
  _TierInfo(
    level: 1,
    name: 'برونز',
    looks: [
      '5 إطارات ثابتة لصورة الحساب',
      'خلفيتان للحساب',
      'فقاعتا دردشة',
      'شارة برونز بجانب الاسم',
    ],
    features: [
      'التخصيص مع معاينة المظهر قبل تطبيقه',
    ],
  ),
  _TierInfo(level: 2, name: 'بريميوم', looks: [], features: []),
  _TierInfo(level: 3, name: 'بريميوم بلس', looks: [], features: []),
  _TierInfo(level: 4, name: 'VIP', looks: [], features: []),
  _TierInfo(level: 5, name: 'VIP Plus', looks: [], features: []),
  _TierInfo(level: 6, name: 'MAX', looks: [], features: []),
];

// ألوان البرونز: تدرج نحاسي دافئ
const List<Color> _bronzeGradient = [
  Color(0xFFD9A066),
  Color(0xFFA86B35),
  Color(0xFF6B4020),
];

class PackagesScreen extends StatelessWidget {
  const PackagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final tierRef = FirebaseDatabase.instance.ref('users/$uid/tier');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الباقات')),
        body: StreamBuilder<DatabaseEvent>(
          stream: tierRef.onValue,
          builder: (context, snapshot) {
            final value = snapshot.data?.snapshot.value;
            final current = value is num ? value.toInt() : 0;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (current == 0)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'لا تملك باقة حالياً',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                if (current >= 1) _BadgeToggle(uid: uid),
                for (final tier in _tiers) _TierCard(tier: tier, current: current),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  final _TierInfo tier;
  final int current;

  const _TierCard({required this.tier, required this.current});

  @override
  Widget build(BuildContext context) {
    if (tier.level == 1) {
      return _BronzeCard(tier: tier, isCurrent: tier.level == current);
    }

    final isCurrent = tier.level == current;
    final hasDetails = tier.looks.isNotEmpty || tier.features.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isCurrent
            ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  tier.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                const Spacer(),
                if (isCurrent)
                  Text(
                    'باقتك الحالية',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (!hasDetails)
              const Text(
                'التفاصيل قريباً',
                style: TextStyle(color: Colors.grey),
              ),
          ],
        ),
      ),
    );
  }
}

/// مفتاح إظهار شارة البرونز أو إخفائها. عند الإخفاء تظهر علامة التوثيق (إن وُجدت)
class _BadgeToggle extends StatelessWidget {
  final String uid;

  const _BadgeToggle({required this.uid});

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseDatabase.instance.ref('users/$uid/badgeHidden');

    return StreamBuilder<DatabaseEvent>(
      stream: ref.onValue,
      builder: (context, snap) {
        final hidden = snap.data?.snapshot.value == true;

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          child: SwitchListTile(
            title: const Text(
              'إظهار شارة البرونز بجانب اسمي',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'عند إخفائها تظهر علامة التوثيق إن كان حسابك موثقاً',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            value: !hidden,
            onChanged: (show) async {
              try {
                if (show) {
                  await ref.remove();
                } else {
                  await ref.set(true);
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تعذر تغيير الإعداد: $e')),
                  );
                }
              }
            },
          ),
        );
      },
    );
  }
}

/// بطاقة باقة البرونز: تدرج نحاسي وأيقونة وشارة الباقة الحالية
class _BronzeCard extends StatelessWidget {
  final _TierInfo tier;
  final bool isCurrent;

  const _BronzeCard({required this.tier, required this.isCurrent});

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(color: Colors.white, fontSize: 14, height: 1.5);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: _bronzeGradient,
        ),
        border: isCurrent
            ? Border.all(color: Colors.white, width: 2)
            : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x553A1E0A),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.military_tech_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                tier.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const Spacer(),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'باقتك الحالية',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'المظاهر',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (final item in tier.looks) Text('• $item', style: text),
          const SizedBox(height: 12),
          const Text(
            'المزايا',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (final item in tier.features) Text('• $item', style: text),
        ],
      ),
    );
  }
}
