import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../mivo/mivo_publisher.dart';

/// شاشة نشر فيديو في ميفو: اختيار من المعرض أو تسجيل بالكاميرا، ثم وصف ونشر.
class MivoPublishScreen extends StatefulWidget {
  const MivoPublishScreen({super.key});

  @override
  State<MivoPublishScreen> createState() => _MivoPublishScreenState();
}

class _MivoPublishScreenState extends State<MivoPublishScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();

  static const _maxDuration = Duration(seconds: MivoPublisher.maxSeconds);

  File? _file;
  VideoPlayerController? _preview;
  bool _busy = false;
  // true أثناء ضغط الفيديو، ثم false عند بدء الرفع
  bool _compressing = false;
  String? _error;
  double _fraction = 0;

  @override
  void dispose() {
    _preview?.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await ImagePicker().pickVideo(
      source: source,
      maxDuration: _maxDuration,
    );
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    final controller = VideoPlayerController.file(file);
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _error = 'تعذر قراءة الفيديو');
      return;
    }

    // منتقي الصور لا يلتزم بالحد دائماً، فنتحقق هنا
    if (controller.value.duration > _maxDuration) {
      await controller.dispose();
      if (mounted) {
        setState(() => _error = 'الحد الأقصى دقيقة واحدة، اختر فيديو أقصر');
      }
      return;
    }

    if (!mounted) {
      await controller.dispose();
      return;
    }
    final old = _preview;
    controller
      ..setLooping(true)
      ..play();
    setState(() {
      _file = file;
      _preview = controller;
      _error = null;
    });
    await old?.dispose();
  }

  Future<void> _publish() async {
    final file = _file;
    if (file == null) return;
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'اكتب عنواناً للفيديو');
      return;
    }

    FocusScope.of(context).unfocus();
    _preview?.pause();
    setState(() {
      _busy = true;
      _compressing = true;
      _error = null;
      _fraction = 0;
    });
    try {
      await MivoPublisher.publish(
        file: file,
        durationMs: _preview?.value.duration.inMilliseconds ?? 0,
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        hashtags: MivoPublisher.parseHashtags(_tagsCtrl.text),
        onCompressProgress: (f) {
          if (mounted) setState(() => _fraction = f);
        },
        onProgress: (f) {
          if (mounted) {
            setState(() {
              _compressing = false;
              _fraction = f;
            });
          }
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on MivoPublishException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذر النشر، تحقق من الاتصال وحاول مرة أخرى';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;

    // لا يمكن الخروج أثناء الرفع
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          title: const Text('منشور جديد',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: preview == null ? _emptyState() : _editor(preview),
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      key: const ValueKey('empty'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2A2A2A), Color(0xFF121212)],
                ),
              ),
              child: const Icon(Icons.movie_creation_outlined,
                  size: 44, color: Colors.white),
            ),
            const SizedBox(height: 18),
            const Text(
              'شارك لحظتك',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'فيديو حتى ${MivoPublisher.maxSeconds} ثانية',
              style: TextStyle(color: Colors.white54),
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                _SourceCard(
                  icon: Icons.videocam_rounded,
                  label: 'تسجيل',
                  onTap: () => _pick(ImageSource.camera),
                ),
                const SizedBox(width: 14),
                _SourceCard(
                  icon: Icons.photo_library_rounded,
                  label: 'المعرض',
                  onTap: () => _pick(ImageSource.gallery),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              _errorText(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _editor(VideoPlayerController preview) {
    return Column(
      key: const ValueKey('editor'),
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _previewCard(preview)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed:
                          _busy ? null : () => _pick(ImageSource.camera),
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white70),
                      icon: const Icon(Icons.videocam_outlined, size: 20),
                      label: const Text('إعادة التسجيل'),
                    ),
                    TextButton.icon(
                      onPressed:
                          _busy ? null : () => _pick(ImageSource.gallery),
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white70),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                      label: const Text('فيديو آخر'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Field(
                  controller: _titleCtrl,
                  hint: 'العنوان (مطلوب)',
                  icon: Icons.title_rounded,
                  enabled: !_busy,
                ),
                const SizedBox(height: 10),
                _Field(
                  controller: _descCtrl,
                  hint: 'اكتب وصفاً...',
                  icon: Icons.notes_rounded,
                  maxLines: 3,
                  enabled: !_busy,
                ),
                const SizedBox(height: 10),
                _Field(
                  controller: _tagsCtrl,
                  hint: '#رحلة #flutter',
                  icon: Icons.tag_rounded,
                  enabled: !_busy,
                ),
              ],
            ),
          ),
        ),
        _bottomBar(),
      ],
    );
  }

  Widget _previewCard(VideoPlayerController preview) {
    final height =
        (MediaQuery.of(context).size.height * 0.38).clamp(220.0, 420.0).toDouble();
    return GestureDetector(
      onTap: () {
        if (_busy) return;
        preview.value.isPlaying ? preview.pause() : preview.play();
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: height,
          width: height * 9 / 16,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: preview.value.size.width,
                  height: preview.value.size.height,
                  child: VideoPlayer(preview),
                ),
              ),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: preview,
                builder: (_, value, __) => AnimatedOpacity(
                  opacity: value.isPlaying ? 0 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: const Center(
                    child: Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 56),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // زر النشر والتقدم ثابتان أسفل الشاشة
  Widget _bottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) ...[
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _fraction),
              duration: const Duration(milliseconds: 250),
              builder: (_, v, __) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 5,
                  color: Colors.white,
                  backgroundColor: Colors.white12,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_error != null) ...[
            _errorText(),
            const SizedBox(height: 10),
          ],
          FilledButton.icon(
            onPressed: _busy ? null : _publish,
            icon: const Icon(Icons.arrow_upward_rounded, size: 20),
            label: Text(
              _busy
                  ? (_compressing
                      ? 'جارٍ ضغط الفيديو ${(_fraction * 100).round()}%'
                      : 'جارٍ الرفع ${(_fraction * 100).round()}%')
                  : 'نشر',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white24,
              disabledForegroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorText() {
    return Text(
      _error!,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.redAccent),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Column(
              children: [
                Icon(icon, color: Colors.white, size: 32),
                const SizedBox(height: 10),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.maxLines = 1,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final int maxLines;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color),
        );
    return TextField(
      controller: controller,
      maxLines: maxLines,
      enabled: enabled,
      style: const TextStyle(color: Colors.white),
      cursorColor: Colors.white,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
        prefixIcon: Icon(icon, color: Colors.white54, size: 20),
        filled: true,
        fillColor: const Color(0xFF161616),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        disabledBorder: border(Colors.transparent),
        focusedBorder: border(Colors.white38),
      ),
    );
  }
}
