import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../mivo/mivo_avatar_view.dart';
import '../mivo/mivo_firebase.dart';
import '../mivo/mivo_profile_service.dart';

/// تعديل حساب ميفو: الصورة، والاسم (كل 5 أيام)، واليوز (كل 14 يوماً).
class MivoEditProfileScreen extends StatefulWidget {
  const MivoEditProfileScreen({super.key});

  @override
  State<MivoEditProfileScreen> createState() => _MivoEditProfileScreenState();
}

class _MivoEditProfileScreenState extends State<MivoEditProfileScreen> {
  bool _uploading = false;
  bool _liftChecked = false;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text(
            'تعديل الحساب',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ),
        body: FutureBuilder<FirebaseDatabase>(
          future: MivoFirebase.database,
          builder: (context, dbSnap) {
            final db = dbSnap.data;
            final uid = MivoFirebase.currentUid;
            if (db == null || uid == null) {
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            }
            return StreamBuilder<DatabaseEvent>(
              stream: db.ref('mivo_users/$uid').onValue,
              builder: (context, snap) {
                final raw = snap.data?.snapshot.value;
                final data = raw is Map
                    ? Map<String, dynamic>.from(raw)
                    : <String, dynamic>{};
                _liftUnchangedCooldown(db, uid, data);
                return _buildBody(uid, data);
              },
            );
          },
        ),
      ),
    );
  }

  /// الحساب الذي لم يغيّر اسمه أو يوزره بعد إنشائه يحمل طابع التغيير نفسه
  /// الذي وضعه التسجيل (createdAt). هذا الطابع لا يمثل تغييراً فعلياً،
  /// فنفك التقييد عنه ونحذفه من الملف الخاص مرة واحدة.
  void _liftUnchangedCooldown(
      FirebaseDatabase db, String uid, Map<String, dynamic> data) {
    if (_liftChecked) return;
    _liftChecked = true;
    final updates = <String, Object?>{};
    if (_isUnchanged(data, 'lastNameChangeAt')) {
      updates['lastNameChangeAt'] = null;
    }
    if (_isUnchanged(data, 'lastUsernameChangeAt')) {
      updates['lastUsernameChangeAt'] = null;
    }
    if (updates.isEmpty) return;
    db.ref('mivo_users/$uid').update(updates).catchError((_) {});
  }

  static bool _isUnchanged(Map<String, dynamic> data, String field) {
    final created = data['createdAt'];
    return created is num && data[field] == created;
  }

  Widget _buildBody(String uid, Map<String, dynamic> data) {
    final name = (data['name'] ?? '').toString();
    final username = (data['username'] ?? '').toString();
    final avatarKey = (data['avatarKey'] ?? '').toString();
    final avatarUpdatedAt = data['avatarUpdatedAt'] is num
        ? (data['avatarUpdatedAt'] as num).toInt()
        : null;
    final nameWait = _isUnchanged(data, 'lastNameChangeAt')
        ? null
        : MivoProfileService.nameWait(_asInt(data['lastNameChangeAt']));
    final usernameWait = _isUnchanged(data, 'lastUsernameChangeAt')
        ? null
        : MivoProfileService.usernameWait(_asInt(data['lastUsernameChangeAt']));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: GestureDetector(
            onTap: _uploading ? null : () => _pickAvatar(uid),
            child: Stack(
              alignment: Alignment.center,
              children: [
                MivoAvatarView(
                  name: name,
                  avatarKey: avatarKey,
                  avatarUpdatedAt: avatarUpdatedAt,
                  radius: 48,
                ),
                if (_uploading)
                  const CircularProgressIndicator(color: Colors.white),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _uploading ? null : () => _pickAvatar(uid),
            child: const Text(
              'تغيير الصورة',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _EditTile(
          icon: Icons.badge_outlined,
          label: 'الاسم',
          value: name,
          wait: nameWait,
          onTap: () => _editName(uid, name, nameWait),
        ),
        _EditTile(
          icon: Icons.alternate_email_rounded,
          label: 'اليوزر',
          value: '@$username',
          wait: usernameWait,
          onTap: () => _editUsername(uid, username, usernameWait),
        ),
        const SizedBox(height: 12),
        const Text(
          'يمكن تغيير الاسم كل 5 أيام، واليوزر كل 14 يوماً.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    );
  }

  Future<void> _pickAvatar(String uid) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await picked.readAsBytes();
      await MivoProfileService.uploadAvatar(uid, bytes);
      _toast('تم تحديث الصورة');
    } catch (_) {
      _toast('تعذر رفع الصورة، تحقق من الاتصال');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _editName(String uid, String current, Duration? wait) async {
    if (wait != null) {
      _toast('يمكن تغيير الاسم ${_fmt(wait)}');
      return;
    }
    final text = await _askText(
      title: 'تغيير الاسم',
      initial: current,
      maxLength: 20,
    );
    if (text == null || text == current) return;
    try {
      await MivoProfileService.changeName(uid, text);
      _toast('تم تغيير الاسم');
    } catch (_) {
      _toast('تعذر تغيير الاسم، حاول مرة أخرى');
    }
  }

  Future<void> _editUsername(
      String uid, String current, Duration? wait) async {
    if (wait != null) {
      _toast('يمكن تغيير اليوز ${_fmt(wait)}');
      return;
    }
    final text = await _askText(
      title: 'تغيير اليوز',
      initial: current,
      maxLength: 20,
      hint: 'حروف إنجليزية وأرقام و_ فقط (3 إلى 20)',
      validator: (v) => RegExp(r'^[A-Za-z0-9_]{3,20}$').hasMatch(v)
          ? null
          : 'اليوز غير صالح',
    );
    if (text == null || text == current) return;
    final error = await MivoProfileService.changeUsername(
      uid: uid,
      oldUsername: current,
      newUsername: text,
    );
    _toast(error ?? 'تم تغيير اليوز');
  }

  Future<String?> _askText({
    required String title,
    required String initial,
    required int maxLength,
    String? hint,
    String? Function(String value)? validator,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextAskDialog(
        title: title,
        initial: initial,
        maxLength: maxLength,
        hint: hint,
        validator: validator,
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
  }

  static int? _asInt(dynamic v) => v is num ? v.toInt() : null;

  static String _fmt(Duration d) {
    final days = (d.inHours / 24).ceil();
    if (days >= 2) return 'بعد $days أيام';
    if (days == 1) return 'بعد يوم';
    final hours = d.inHours.clamp(1, 23);
    return 'بعد $hours ساعة';
  }
}

class _EditTile extends StatelessWidget {
  const _EditTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.wait,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Duration? wait;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final locked = wait != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        leading: Icon(icon, color: Colors.white),
        title: Text(label, style: const TextStyle(color: Colors.white70)),
        subtitle: Text(
          value,
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        trailing: locked
            ? const Icon(Icons.lock_clock_outlined,
                color: Colors.white38, size: 20)
            : const Icon(Icons.edit_outlined, color: Colors.white54, size: 20),
        onTap: onTap,
      ),
    );
  }
}

class _TextAskDialog extends StatefulWidget {
  const _TextAskDialog({
    required this.title,
    required this.initial,
    required this.maxLength,
    this.hint,
    this.validator,
  });

  final String title;
  final String initial;
  final int maxLength;
  final String? hint;
  final String? Function(String value)? validator;

  @override
  State<_TextAskDialog> createState() => _TextAskDialogState();
}

class _TextAskDialogState extends State<_TextAskDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'اكتب قيمة');
      return;
    }
    final error = widget.validator?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: widget.maxLength,
          decoration: InputDecoration(
            hintText: widget.hint,
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _submit,
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
