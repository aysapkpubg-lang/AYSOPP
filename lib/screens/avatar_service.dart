import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import '../chat_api/current_user.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

// يجب أن يطابق الحد في قاعدة avatars داخل Realtime Database
const int kMaxAvatarChars = 100000;

/// يحوّل نص Base64 إلى صورة قابلة للعرض، أو null إن لم توجد صورة
// ذاكرة مؤقتة للصور المفكوكة، حتى لا تُفكّ الصورة نفسها في كل بناء للشاشة
const int _kAvatarCacheMax = 100;
final Map<String, MemoryImage> _avatarCache = <String, MemoryImage>{};

ImageProvider? avatarProvider(String? b64) {
  if (b64 == null || b64.isEmpty) return null;
  final cached = _avatarCache[b64];
  if (cached != null) return cached;
  try {
    final provider = MemoryImage(base64Decode(b64));
    // إزالة أقدم عنصر عند تجاوز الحد (Map تحفظ ترتيب الإدخال)
    if (_avatarCache.length >= _kAvatarCacheMax) {
      _avatarCache.remove(_avatarCache.keys.first);
    }
    _avatarCache[b64] = provider;
    return provider;
  } catch (_) {
    return null;
  }
}

/// يختار صورة من المعرض ويحفظها في avatars/<uid>
/// يعيد النص Base64 المحفوظ، أو null إذا ألغى المستخدم الاختيار
/// يرمي Exception بنص عربي مفهوم إذا كانت الصورة كبيرة جداً
Future<String?> pickAndSaveAvatar() {
  final uid = currentUserId()!;
  return _pickAndSave('avatars/$uid');
}

/// نفس الطريقة لصورة الجروب، وتُحفظ في group_avatars/<gid>
Future<String?> pickAndSaveGroupAvatar(String gid) {
  return _pickAndSave('group_avatars/$gid');
}

Future<String?> _pickAndSave(String path) async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 256,
    maxHeight: 256,
    imageQuality: 70,
  );
  if (picked == null) return null;

  final Uint8List bytes = await picked.readAsBytes();
  final String b64 = base64Encode(bytes);

  if (b64.length > kMaxAvatarChars) {
    throw Exception('الصورة كبيرة، اختر صورة أصغر');
  }

  await FirebaseDatabase.instance.ref(path).set(b64);
  return b64;
}

/// يختار صورة من المعرض ويعيد نصها (base64) دون حفظها في Firebase.
/// الحفظ يتم على الخادم من شاشة التعديل.
Future<String?> pickAvatarForServer() async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 256,
    maxHeight: 256,
    imageQuality: 70,
  );
  if (picked == null) return null;

  final Uint8List bytes = await picked.readAsBytes();
  final String b64 = base64Encode(bytes);

  if (b64.length > kMaxAvatarChars) {
    throw Exception('الصورة كبيرة، اختر صورة أصغر');
  }
  return b64;
}
