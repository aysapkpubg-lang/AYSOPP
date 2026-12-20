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
    await _preview?.dispose();
    controller
      ..setLooping(true)
      ..play();
    setState(() {
      _file = file;
      _preview = controller;
      _error = null;
    });
  }

  Future<void> _publish() async {
    final file = _file;
    if (file == null) return;
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'اكتب عنواناً للفيديو');
      return;
    }

    setState(() {
      _busy = true;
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
        onProgress: (f) {
          if (mounted) setState(() => _fraction = f);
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
    final hasVideo = preview != null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('منشور جديد'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 9 / 16,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: hasVideo
                        ? GestureDetector(
                            key: const ValueKey('preview'),
                            onTap: () {
                              final c = preview;
                              c.value.isPlaying ? c.pause() : c.play();
                            },
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: preview.value.size.width,
                                height: preview.value.size.height,
                                child: VideoPlayer(preview),
                              ),
                            ),
                          )
                        : Container(
                            key: const ValueKey('picker'),
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.video_library_outlined,
                                  size: 56,
                                  color: Colors.white38,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'حتى ${MivoPublisher.maxSeconds} ثانية',
                                  style: const TextStyle(color: Colors.white54),
                                ),
                                const SizedBox(height: 20),
                                _SourceButton(
                                  icon: Icons.photo_library_outlined,
                                  label: 'من المعرض',
                                  onTap: () => _pick(ImageSource.gallery),
                                ),
                                const SizedBox(height: 10),
                                _SourceButton(
                                  icon: Icons.videocam_outlined,
                                  label: 'تسجيل بالكاميرا',
                                  onTap: () => _pick(ImageSource.camera),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
              if (hasVideo) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.center,
                  child: TextButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: const Text('اختيار فيديو آخر'),
                  ),
                ),
              ],
              const SizedBox(height: 16),

              _Field(controller: _titleCtrl, label: 'العنوان', enabled: !_busy),
              const SizedBox(height: 12),
              _Field(
                controller: _descCtrl,
                label: 'الوصف',
                maxLines: 3,
                enabled: !_busy,
              ),
              const SizedBox(height: 12),
              _Field(
                controller: _tagsCtrl,
                label: 'الهاشتاجات، مثل #رحلة #flutter',
                enabled: !_busy,
              ),

              if (_busy) ...[
                const SizedBox(height: 16),
                Text(
                  'جارٍ رفع الفيديو... ${(_fraction * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _fraction,
                    minHeight: 6,
                    color: Colors.white,
                    backgroundColor: Colors.white12,
                  ),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ],

              const SizedBox(height: 20),
              FilledButton(
                onPressed: (!hasVideo || _busy) ? null : _publish,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: Colors.white24,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _busy ? 'جارٍ النشر...' : 'نشر',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white30),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.maxLines = 1,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final int maxLines;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      enabled: enabled,
      style: const TextStyle(color: Colors.white),
      cursorColor: Colors.white,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        filled: true,
        fillColor: Colors.white10,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
