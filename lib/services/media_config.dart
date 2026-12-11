/// أنواع الوسائط المدعومة
enum MediaKind { image, video, audio, file }

/// إعدادات الوسائط
/// عند التغيير عدّل هذا الملف فقط.
class MediaConfig {
  MediaConfig._();

  /// الحدود القصوى لحجم كل نوع (بالبايت)
  static const int maxImageBytes = 10 * 1024 * 1024;
  static const int maxVideoBytes = 100 * 1024 * 1024;
  static const int maxAudioBytes = 25 * 1024 * 1024;
  static const int maxFileBytes = 50 * 1024 * 1024;

  /// مهلة الاتصال والرفع
  static const Duration timeout = Duration(minutes: 3);

}
