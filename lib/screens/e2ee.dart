import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// التشفير التام بين الطرفين للرسائل الخاصة: X25519 + HKDF-SHA256 + AES-256-GCM.
/// المفتاح الخاص لا يغادر الجهاز، وقاعدة البيانات تحفظ المفتاح العام فقط.
class E2ee {
  // تخزين مشفّر بمفتاح من Android Keystore
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  static final _x25519 = X25519();
  static final _aes = AesGcm.with256bits();
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  static final Map<String, Future<SimpleKeyPair>> _keyPairs = {};

  static String get _uid => FirebaseAuth.instance.currentUser!.uid;

  static Future<SimpleKeyPair> _keyPair() {
    final uid = _uid;
    return _keyPairs.putIfAbsent(uid, () async {
      try {
        final saved = await _storage.read(key: 'e2ee_private_$uid');
        if (saved != null) {
          return await _x25519.newKeyPairFromSeed(base64Decode(saved));
        }
        final pair = await _x25519.newKeyPair();
        await _storage.write(
          key: 'e2ee_private_$uid',
          value: base64Encode(await pair.extractPrivateKeyBytes()),
        );
        return pair;
      } catch (_) {
        // نسمح بإعادة المحاولة لاحقاً
        _keyPairs.remove(uid);
        rethrow;
      }
    });
  }

  static Future<String> myPublicKey() async {
    final pair = await _keyPair();
    return base64Encode((await pair.extractPublicKey()).bytes);
  }

  /// ينشر المفتاح العام لهذا الجهاز (آخر جهاز يسجل الدخول هو المعتمد)
  static Future<void> publish() async {
    final key = await myPublicKey();
    final ref = FirebaseDatabase.instance.ref('public_keys/$_uid');
    if ((await ref.get()).value != key) await ref.set(key);
  }

  // ---------- مفاتيح الطرف الآخر المعتمدة على هذا الجهاز ----------

  static String _trustKey(String otherUid) => 'e2ee_trust_${_uid}_$otherUid';

  /// المفاتيح التي اعتُمدت للطرف الآخر (الأخير هو الحالي)
  static Future<List<String>> trustedKeys(String otherUid) async {
    final raw = await _storage.read(key: _trustKey(otherUid));
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<String>();
  }

  static Future<void> trust(String otherUid, String publicKey) async {
    final keys = await trustedKeys(otherUid)
      ..remove(publicKey)
      ..add(publicKey);
    await _storage.write(key: _trustKey(otherUid), value: jsonEncode(keys));
  }

  // ---------- التشفير ----------

  static Future<SecretKey> _chatKey(String peerPublicKey, String chatId) async {
    final shared = await _x25519.sharedSecretKey(
      keyPair: await _keyPair(),
      remotePublicKey: SimplePublicKey(
        base64Decode(peerPublicKey),
        type: KeyPairType.x25519,
      ),
    );
    return _hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode(chatId),
      info: utf8.encode('aysopp-e2ee-v1'),
    );
  }

  // يربط الرسالة بمحادثتها ومرسلها، فلا يمكن نقلها أو نسبتها لغيره
  static List<int> _aad(String chatId, String sender) =>
      utf8.encode('$chatId|$sender');

  /// يعيد حقول الرسالة المشفرة الجاهزة للحفظ
  static Future<Map<String, Object>> encrypt({
    required String text,
    required String chatId,
    required String peerPublicKey,
  }) async {
    final box = await _aes.encrypt(
      utf8.encode(text),
      secretKey: await _chatKey(peerPublicKey, chatId),
      aad: _aad(chatId, _uid),
    );
    return {
      'v': 1,
      'c': base64Encode(box.cipherText),
      'n': base64Encode(box.nonce),
      'm': base64Encode(box.mac.bytes),
      'sk': await myPublicKey(),
      'rk': peerPublicKey,
    };
  }

  /// يعيد null إذا تعذر فك التشفير (مفتاح جهاز آخر، أو مفتاح غير معتمد، أو عبث)
  static Future<String?> decrypt(
    Map<String, dynamic> m, {
    required String chatId,
    required List<String> trusted,
  }) async {
    try {
      final sender = m['sender'] as String;
      final mine = sender == _uid;
      final myKey = mine ? m['sk'] : m['rk'];
      final peerKey = (mine ? m['rk'] : m['sk']) as String;
      if (myKey != await myPublicKey() || !trusted.contains(peerKey)) {
        return null;
      }
      final clear = await _aes.decrypt(
        SecretBox(
          base64Decode(m['c'] as String),
          nonce: base64Decode(m['n'] as String),
          mac: Mac(base64Decode(m['m'] as String)),
        ),
        secretKey: await _chatKey(peerKey, chatId),
        aad: _aad(chatId, sender),
      );
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  /// رمز الأمان: يجب أن يتطابق عند الطرفين
  static Future<String> safetyNumber(String peerPublicKey) async {
    final keys = [await myPublicKey(), peerPublicKey]..sort();
    final hash = await Sha256().hash(utf8.encode(keys.join('|')));
    final hex = hash.bytes
        .take(16)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return List.generate(8, (i) => hex.substring(i * 4, i * 4 + 4)).join(' ');
  }
}
