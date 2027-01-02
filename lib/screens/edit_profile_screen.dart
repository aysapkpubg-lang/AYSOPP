import '../chat_api/profile_extra.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'avatar_service.dart';
import 'bio_card.dart';
import 'social_links.dart';
import 'username.dart';

// المدة المطلوبة بين كل تغيير وآخر
const Duration kNameChangeCooldown = Duration(days: 5);
const Duration kUsernameChangeCooldown = Duration(days: 10);

bool _sameLinks(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final String _uid = currentUserId()!;
  final _name = TextEditingController();
  final _username = TextEditingController();

  // السيرة الذاتية ومحاذاتها
  final _bio = TextEditingController();
  String _oldBio = '';
  bool _bioCentered = false;
  bool _oldBioCentered = false;

  // روابط التواصل: حقل لكل منصة
  final Map<String, TextEditingController> _links = {
    for (final p in kSocialPlatforms) p.id: TextEditingController(),
  };
  Map<String, String> _oldLinks = {};
  final Set<String> _linkInvalid = {};

  String _oldName = '';
  String _oldUsername = '';
  Duration _nameWait = Duration.zero;
  Duration _usernameWait = Duration.zero;
  bool _loading = true;
  bool _saving = false;
  // الصورة الشخصية وحالة رفعها (تُحفظ فور الاختيار، ولا تنتظر زر حفظ)
  ImageProvider? _avatar;
  bool _avatarBusy = false;

  bool get _nameLocked => _nameWait > Duration.zero;
  bool get _usernameLocked => _usernameWait > Duration.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    for (final c in _links.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // الوقت المتبقي حتى يسمح بالتغيير مرة أخرى
  Duration _remaining(dynamic changedAt, Duration cooldown, int nowMs) {
    if (changedAt is! num) return Duration.zero;
    final unlockMs = changedAt.toInt() + cooldown.inMilliseconds;
    final left = unlockMs - nowMs;
    return left > 0 ? Duration(milliseconds: left) : Duration.zero;
  }

  String _formatWait(Duration d) {
    if (d.inDays >= 1) {
      final hours = d.inHours - d.inDays * 24;
      return hours > 0
          ? '${d.inDays} يوم و $hours ساعة'
          : '${d.inDays} يوم';
    }
    if (d.inHours >= 1) return '${d.inHours} ساعة';
    final minutes = d.inMinutes < 1 ? 1 : d.inMinutes;
    return '$minutes دقيقة';
  }

  Future<void> _load() async {
    try {
      final db = FirebaseDatabase.instance;
      final snap = await db.ref('users/$_uid').get();
      final data = snap.value as Map<dynamic, dynamic>? ?? {};

      // وقت الخادم حتى لا يتلاعب المستخدم بساعة الجهاز
      int offset = 0;
      try {
        final o = await db.ref('.info/serverTimeOffset').get();
        offset = (o.value as num?)?.toInt() ?? 0;
      } catch (_) {}
      final nowMs = DateTime.now().millisecondsSinceEpoch + offset;

      try {
        _avatar = avatarProvider((await fetchProfileExtra(_uid))?['avatar'] as String?);
      } catch (_) {}

      final extra = await fetchProfileExtra(_uid);
      _oldName = (extra?['display_name'] ?? data['name'] ?? '') as String;
      _oldUsername = (extra?['username'] ?? data['username'] ?? '') as String;
      _name.text = _oldName;
      _username.text = _oldUsername;
      _nameWait = _remaining(extra?['name_changed_at_ms'], kNameChangeCooldown, nowMs);
      _usernameWait =
          _remaining(extra?['username_changed_at_ms'], kUsernameChangeCooldown, nowMs);

      final bioRaw = extra?['bio'];
      if (bioRaw is String) _oldBio = bioRaw.trim();
      _bio.text = _oldBio;
      _bioCentered = _oldBioCentered;

      try {
        final lv = extra?['social_links'];
        if (lv is Map) {
          for (final p in kSocialPlatforms) {
            final raw = lv[p.id];
            final clean = raw is String ? p.parse(raw) : null;
            if (clean != null) _oldLinks[p.id] = clean;
          }
        }
      } catch (_) {}
      for (final p in kSocialPlatforms) {
        _links[p.id]!.text = _oldLinks[p.id] ?? '';
      }
    } catch (e) {
      _showMessage('تعذر تحميل البيانات: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeAvatar() async {
    if (_avatarBusy) return;
    setState(() => _avatarBusy = true);
    try {
      final b64 = await pickAvatarForServer();
      if (b64 != null) {
        final status = await saveProfileAccount(avatar: b64);
        if (status != 200) throw Exception('تعذر حفظ الصورة على الخادم');
        // نسخة احتياطية في Firebase للشاشات التي ما زالت تقرأ منه
        await FirebaseDatabase.instance.ref('avatars/$_uid').set(b64);
      }
      if (b64 != null && mounted) {
        setState(() => _avatar = avatarProvider(b64));
        _showMessage('تم تحديث الصورة');
      }
    } on FirebaseException catch (e) {
      _showMessage('تعذر حفظ الصورة: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final newUsername = _username.text.trim().toLowerCase();
    final bioText = _bio.text.trim().replaceAll(RegExp(r'\n{3,}'), '\n\n');

    // الروابط: نتحقق منها كلها قبل أي حفظ
    final links = <String, String>{};
    final invalid = <String>{};
    for (final p in kSocialPlatforms) {
      final text = _links[p.id]!.text.trim();
      if (text.isEmpty) continue;
      final clean = p.parse(text);
      if (clean == null) {
        invalid.add(p.id);
      } else {
        links[p.id] = clean;
      }
    }
    if (invalid.isNotEmpty) {
      setState(() {
        _linkInvalid
          ..clear()
          ..addAll(invalid);
      });
      _showMessage('تحقق من روابط التواصل المكتوبة');
      return;
    }

    final nameChanged = !_nameLocked && name != _oldName;
    final usernameChanged = !_usernameLocked && newUsername != _oldUsername;
    final bioChanged = bioText != _oldBio;
    final linksChanged = !_sameLinks(links, _oldLinks);

    if (!nameChanged && !usernameChanged && !bioChanged && !linksChanged) {
      _showMessage('لم يتم إجراء أي تغيير');
      return;
    }

    if (nameChanged && name.isEmpty) {
      _showMessage('أدخل الاسم');
      return;
    }
    if (usernameChanged) {
      final error = validateUsername(newUsername);
      if (error != null) {
        _showMessage(error);
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final accountStatus = await saveProfileAccount(
        displayName: nameChanged ? name : null,
        username: usernameChanged ? newUsername : null,
      );
      if (accountStatus == 429) {
        _showMessage('لا يمكن التغيير الآن، انتظر فترة الانتظار');
        return;
      }
      if (accountStatus == 409) {
        _showMessage('اسم المستخدم مستخدم، اختر اسماً آخر');
        return;
      }
      if (accountStatus != 200 && (nameChanged || usernameChanged)) {
        throw Exception('تعذر حفظ الاسم على الخادم');
      }
      if (usernameChanged) {
        // حجز الاسم الجديد أولاً
        final claimed = await claimUsername(_uid, newUsername);
        if (!claimed) {
          _showMessage('اسم المستخدم مستخدم، اختر اسماً آخر');
          return;
        }
      }

      final db = FirebaseDatabase.instance;
      final updates = <String, Object?>{};
      if (nameChanged) {
        updates['name'] = name;
        updates['nameChangedAt'] = ServerValue.timestamp;
      }
      if (usernameChanged) {
        updates['username'] = newUsername;
        updates['usernameChangedAt'] = ServerValue.timestamp;
      }
      if (updates.isNotEmpty) {
        await db.ref('users/$_uid').update(updates);
      }

      if (bioChanged || linksChanged) {
        final saved = await saveProfileExtra(
          bio: bioChanged ? bioText : null,
          links: linksChanged ? links : null,
        );
        if (!saved) throw Exception('تعذر حفظ التعديلات على الخادم');
      }

      // تحرير الاسم القديم بعد نجاح التحديث (فشله لا يلغي الحفظ)
      if (usernameChanged && _oldUsername.isNotEmpty) {
        try {
          await db.ref('usernames/$_oldUsername').remove();
        } catch (_) {}
      }

      _showMessage('تم حفظ التغييرات');
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseException catch (e) {
      _showMessage('خطأ في قاعدة البيانات: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage('حدث خطأ غير متوقع: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // الصورة الشخصية بإطار متدرج وزر كاميرا
  Widget _avatarPicker() {
    final theme = Theme.of(context);
    return Column(
      children: [
        GestureDetector(
          onTap: _avatarBusy ? null : _changeAvatar,
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF4D9BE6), Color(0xFF7C6CF2)],
                  ),
                ),
                child: CircleAvatar(
                  radius: 58,
                  backgroundImage: _avatar,
                  child: _avatarBusy
                      ? const CircularProgressIndicator()
                      : (_avatar == null
                          ? const Icon(Icons.person_rounded, size: 58)
                          : null),
                ),
              ),
              Positioned(
                bottom: 2,
                left: 2,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E5A99),
                    border: Border.all(
                        color: theme.scaffoldBackgroundColor, width: 3),
                  ),
                  child: const Icon(Icons.camera_alt_rounded,
                      size: 18, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: _avatarBusy ? null : _changeAvatar,
          child: const Text('تغيير الصورة الشخصية',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  // بطاقة حقل واحد: أيقونة وعنوان ثم الحقل وملاحظته
  Widget _fieldCard({
    required IconData icon,
    required Color color,
    required String title,
    required TextEditingController controller,
    required bool locked,
    required String note,
    bool latin = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.07), scheme.surface),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (locked)
                Icon(Icons.lock_clock_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            enabled: !locked,
            autocorrect: !latin,
            textDirection: latin ? TextDirection.ltr : null,
            textAlign: latin ? TextAlign.right : TextAlign.start,
            decoration: InputDecoration(
              filled: true,
              fillColor: scheme.onSurface.withValues(alpha: 0.06),
              border: border,
              enabledBorder: border,
              disabledBorder: border,
              focusedBorder: border.copyWith(
                  borderSide: BorderSide(color: scheme.primary, width: 1.5)),
            ),
          ),
          const SizedBox(height: 8),
          Text(note,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: locked
                      ? const Color(0xFFE8943A)
                      : scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  // صندوق قسم (السيرة، الروابط) بنفس شكل بطاقات الحقول
  Widget _sectionBox({required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.07), scheme.surface),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(IconData icon, Color color, String title) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }

  Widget _bioSection() {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return _sectionBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
              Icons.badge_outlined, const Color(0xFF2EAD8F), 'السيرة الذاتية'),
          const SizedBox(height: 12),
          TextField(
            controller: _bio,
            minLines: 4,
            maxLines: 7,
            maxLength: kMaxBioLength,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'اكتب نبذة عنك...',
              filled: true,
              fillColor: scheme.onSurface.withValues(alpha: 0.06),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                  borderSide: BorderSide(color: scheme.primary, width: 1.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linkField(SocialPlatform p) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _links[p.id],
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: (_) => setState(() => _linkInvalid.remove(p.id)),
        decoration: InputDecoration(
          labelText: p.label,
          hintText: p.hint,
          errorText: _linkInvalid.contains(p.id)
              ? 'معرّف أو رابط غير صالح'
              : null,
          prefixIcon: Icon(p.icon, color: scheme.primary),
          filled: true,
          fillColor: scheme.onSurface.withValues(alpha: 0.06),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
              borderSide: BorderSide(color: scheme.primary, width: 1.5)),
        ),
      ),
    );
  }

  Widget _linksSection() {
    return _sectionBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
              Icons.link_rounded, const Color(0xFF7C6CF2), 'روابط التواصل'),
          const SizedBox(height: 12),
          for (final p in kSocialPlatforms) _linkField(p),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: const Text('تعديل الملف الشخصي',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: Column(
                  children: [
                    _avatarPicker(),
                    const SizedBox(height: 16),
                    _fieldCard(
                      icon: Icons.badge_rounded,
                      color: const Color(0xFF4D9BE6),
                      title: 'الاسم',
                      controller: _name,
                      locked: _nameLocked,
                      note: _nameLocked
                          ? 'يمكنك تغيير الاسم بعد ${_formatWait(_nameWait)}'
                          : 'يمكن تغيير الاسم مرة كل 5 أيام',
                    ),
                    _fieldCard(
                      icon: Icons.alternate_email_rounded,
                      color: const Color(0xFF7C6CF2),
                      title: 'اسم المستخدم',
                      controller: _username,
                      locked: _usernameLocked,
                      latin: true,
                      note: _usernameLocked
                          ? 'يمكنك تغيير اسم المستخدم بعد ${_formatWait(_usernameWait)}'
                          : 'مرة كل 10 أيام • 3 أحرف على الأقل، إنجليزية وأرقام و _',
                    ),
                    _bioSection(),
                    _linksSection(),
                  ],
                ),
              ),
        // زر الحفظ ثابت أسفل الشاشة
        bottomNavigationBar: _loading
            ? null
            : SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16,
                      16 + MediaQuery.of(context).viewInsets.bottom),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                      textStyle: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Text('حفظ التغييرات'),
                  ),
                ),
              ),
      ),
    );
  }
}
