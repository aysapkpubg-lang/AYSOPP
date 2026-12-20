import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/app_database.dart';
import '../../screens/verify_email_screen.dart';

enum RegistrationStatus { loading, ready, needsProfile, taken, error }

/// إكمال بيانات الحساب الموثّق (حجز الاسم والملف الشخصي) قبل فتح التطبيق.
class RegistrationCubit extends Cubit<RegistrationStatus> {
  RegistrationCubit(this.user) : super(RegistrationStatus.loading) {
    load();
  }

  final User user;

  // الحساب الذي اكتمل تسجيله من قبل يُفتح مباشرة بلا شبكة
  static const _readyPrefix = 'registration/ready/';

  Future<void> load() async {
    _set(RegistrationStatus.loading);
    if (await _wasReady()) {
      _set(RegistrationStatus.ready);
      return;
    }
    try {
      // تحديث الرمز أولاً، لأن القواعد تعتمد على حالة التحقق فيه
      await user.getIdToken(true);
      if (!await completePendingRegistration(user)) {
        _set(RegistrationStatus.taken);
        // اسم المستخدم حُجز في الأثناء، فنحذف الحساب ليُنشأ من جديد
        await user.delete();
        return;
      }
      // حسابات Google والهاتف لا تملك ملفاً بعد
      final profile = await FirebaseDatabase.instance
          .ref('users/${user.uid}/username')
          .get();
      if (profile.exists) await _markReady();
      _set(profile.exists
          ? RegistrationStatus.ready
          : RegistrationStatus.needsProfile);
    } catch (_) {
      // فشل الحذف بعد taken لا يغيّر الحالة
      if (state != RegistrationStatus.taken) _set(RegistrationStatus.error);
    }
  }

  Future<bool> _wasReady() async {
    try {
      return await AppDatabase.instance
              .snapshot('$_readyPrefix${user.uid}') ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _markReady() async {
    try {
      await AppDatabase.instance.saveSnapshot('$_readyPrefix${user.uid}', true);
    } catch (_) {
      // لا يوقف فشل الحفظ المحلي فتح التطبيق
    }
  }

  void _set(RegistrationStatus status) {
    if (!isClosed) emit(status);
  }
}
