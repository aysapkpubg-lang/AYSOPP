import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/update_service.dart';

/// نافذة التحديث. في حال الإجبار لا يمكن إغلاقها بالرجوع.
class UpdateDialog extends StatelessWidget {
  final UpdateInfo info;

  const UpdateDialog({super.key, required this.info});

  static Future<void> show(BuildContext context, UpdateInfo info) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !info.force,
      builder: (_) => UpdateDialog(info: info),
    );
  }

  Future<void> _openUpdate() async {
    final uri = Uri.tryParse(info.updateUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = Platform.isAndroid;

    return PopScope(
      canPop: !info.force,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_rounded, size: 40),
        title: Text(info.force ? 'تحديث مطلوب' : 'يوجد تحديث جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الإصدار الجديد: ${info.latestVersion}'),
              if (info.changelog.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'ما الجديد:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ...info.changelog.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $c'),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (!info.force)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('لاحقاً'),
            ),
          // زر الخروج متاح على Android فقط، لأن iOS لا يسمح بإغلاق التطبيق برمجياً
          if (info.force && isAndroid)
            TextButton(
              onPressed: () => SystemNavigator.pop(),
              child: const Text('خروج'),
            ),
          FilledButton(
            onPressed: _openUpdate,
            child: const Text('تحديث الآن'),
          ),
        ],
      ),
    );
  }
}
