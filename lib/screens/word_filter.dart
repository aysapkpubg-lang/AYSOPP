import 'package:firebase_database/firebase_database.dart';

/// إعداد فلتر الكلمات المحظورة لجروب واحد، كما يكتبه المالك في group_filters/<gid>
/// الإجراءات:
///   block: تُمنع الرسالة التي تحتوي كلمة محظورة، ولا تُرسل
///   mask:  تُستبدل الكلمة بنجوم وتُرسل الرسالة
class WordFilter {
  static const String actionBlock = 'block';
  static const String actionMask = 'mask';

  final String action;
  final List<String> words;
  final RegExp? _pattern;

  WordFilter._(this.action, this.words) : _pattern = _buildPattern(words);

  /// يُحمّل الإعداد الحالي للجروب، ويعيد null إن كان الفلتر معطلاً أو فارغاً
  static Future<WordFilter?> load(String gid) async {
    try {
      final v = (await FirebaseDatabase.instance.ref('group_filters/$gid').get())
          .value;
      if (v is! Map || v['enabled'] != true) return null;
      final w = v['words'];
      final words = w is Map ? w.keys.map((k) => '$k').toList() : <String>[];
      if (words.isEmpty) return null;
      final action = v['action'] == actionBlock ? actionBlock : actionMask;
      return WordFilter._(action, words);
    } catch (_) {
      // تعذر تحميل الفلتر: نرسل الرسالة كما هي بدل أن نمنع الجروب كله
      return null;
    }
  }

  /// تحويل الكلمة إلى نمط يطابقها ككلمة كاملة، ويتجاهل حالة الأحرف
  /// والفرق بين الألف بأشكالها (أ إ آ ا)
  static String _wordPattern(String word) {
    final buf = StringBuffer();
    // مرور واحد على الحروف: كل صورة من الألف تصبح مجموعة تطابق أشكالها كلها
    for (final ch in RegExp.escape(word).split('')) {
      buf.write('أإآا'.contains(ch) ? '[اأإآ]' : ch);
    }
    return buf.toString();
  }

  static RegExp? _buildPattern(List<String> words) {
    final clean = words.map((w) => w.trim()).where((w) => w.isNotEmpty).toList()
      // الأطول أولاً حتى لا تُغطى عبارة أطول بعبارة أقصر
      ..sort((a, b) => b.length.compareTo(a.length));
    if (clean.isEmpty) return null;
    final alts = clean.map(_wordPattern).join('|');
    return RegExp(
      '(?<![\\p{L}\\p{N}_])(?:$alts)(?![\\p{L}\\p{N}_])',
      caseSensitive: false,
      unicode: true,
    );
  }

  /// هل تحتوي الرسالة كلمة محظورة؟
  bool hasBanned(String text) => _pattern?.hasMatch(text) ?? false;

  /// يطبّق الإجراء على الرسالة.
  /// يعيد null إن كان الإجراء «منع»، ويعيد النص بعد الاستبدال إن كان «استبدال»
  String? apply(String text) {
    final p = _pattern;
    if (p == null) return text;
    if (action == actionBlock) return hasBanned(text) ? null : text;
    return text.replaceAllMapped(p, (m) => '*' * (m[0]?.length ?? 0));
  }

  /// هل يصلح النص ككلمة محظورة تُحفظ مفتاحاً في قاعدة البيانات؟
  /// مفاتيح Firebase لا تقبل: . # $ [ ] / وأيضاً نص أطول من 30 حرفاً
  static String? validateWord(String raw) {
    final w = raw.trim();
    if (w.isEmpty) return 'اكتب الكلمة أولاً';
    if (w.length > 30) return 'الكلمة طويلة، الحد 30 حرفاً';
    if (RegExp(r'[.#$\[\]/]').hasMatch(w)) {
      return 'لا تستخدم الرموز . # \$ [ ] /';
    }
    return null;
  }
}
