import 'package:flutter/material.dart';

import '../services/update_service.dart';
import 'update_dialog.dart';

/// يفحص التحديث عند كل فتح للتطبيق ويعرض النافذة إذا لزم الأمر.
class UpdateChecker extends StatefulWidget {
  final Widget child;

  const UpdateChecker({super.key, required this.child});

  @override
  State<UpdateChecker> createState() => _UpdateCheckerState();
}

class _UpdateCheckerState extends State<UpdateChecker> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    final info = await UpdateService.check();
    if (!mounted || info == null) return;
    await UpdateDialog.show(context, info);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
