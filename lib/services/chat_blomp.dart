import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import '../config/blomp_chat_config.dart';

/// رفع وتوقيع روابط قراءة لوسائط الدردشات على Blomp (S3 مع AWS Signature V4).
/// خاصة بالدردشات فقط، ومنفصلة عن رافع ميفو في lib/mivo.
class ChatBlomp {
  ChatBlomp._();

  /// مفاتيح الدردشات تبدأ بهذا المسار، والملفات القديمة من Telegram لا تبدأ به
  static const String prefix = 'chat/';

  static bool isChatKey(String id) => id.startsWith(prefix);

  /// يرفع [bytes] إلى [key] داخل الـ bucket.
  static Future<void> upload({
    required String key,
    required Uint8List bytes,
    required String contentType,
    void Function(double fraction)? onProgress,
  }) async {
    final endpoint = Uri.parse(BlompChatConfig.endpoint);
    final path = '/${BlompChatConfig.bucket}/$key';
    final amzDate = _amzDate(DateTime.now().toUtc());
    final dateStamp = amzDate.substring(0, 8);
    final payloadHash = _hex((await Sha256().hash(bytes)).bytes);

    final headers = <String, String>{
      'host': endpoint.host,
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      'content-type': contentType,
    };
    final signedNames = headers.keys.toList()..sort();
    final signedHeaders = signedNames.join(';');
    final canonicalHeaders =
        signedNames.map((h) => '$h:${headers[h]!.trim()}\n').join();

    final canonicalRequest = [
      'PUT',
      _encodePath(path),
      '',
      canonicalHeaders,
      signedHeaders,
      payloadHash,
    ].join('\n');

    final scope = '$dateStamp/${BlompChatConfig.region}/s3/aws4_request';
    final requestHash =
        _hex((await Sha256().hash(utf8.encode(canonicalRequest))).bytes);
    final stringToSign =
        ['AWS4-HMAC-SHA256', amzDate, scope, requestHash].join('\n');

    final signature = _hex(
        await _hmac(await _signingKey(dateStamp), utf8.encode(stringToSign)));

    headers['authorization'] =
        'AWS4-HMAC-SHA256 Credential=${BlompChatConfig.accessKeyId}/$scope, '
        'SignedHeaders=$signedHeaders, Signature=$signature';

    final url = '${BlompChatConfig.endpoint}$path';
    final request = _ProgressRequest('PUT', Uri.parse(url), bytes, onProgress)
      ..headers.addAll(headers)
      ..contentLength = bytes.length;

    final client = http.Client();
    try {
      final streamed =
          await client.send(request).timeout(const Duration(minutes: 5));
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ChatBlompException(res.statusCode, res.body);
      }
      onProgress?.call(1);
    } finally {
      client.close();
    }
  }

  /// رابط قراءة موقّع لملف في الدردشات، صالح لساعة.
  static Future<String> presignGet(String key,
      {int expiresSeconds = 3600}) async {
    final endpoint = Uri.parse(BlompChatConfig.endpoint);
    final path = '/${BlompChatConfig.bucket}/$key';
    final amzDate = _amzDate(DateTime.now().toUtc());
    final dateStamp = amzDate.substring(0, 8);
    final scope = '$dateStamp/${BlompChatConfig.region}/s3/aws4_request';

    final query = <String, String>{
      'X-Amz-Algorithm': 'AWS4-HMAC-SHA256',
      'X-Amz-Credential': '${BlompChatConfig.accessKeyId}/$scope',
      'X-Amz-Date': amzDate,
      'X-Amz-Expires': '$expiresSeconds',
      'X-Amz-SignedHeaders': 'host',
    };
    final canonicalQuery = (query.keys.toList()..sort())
        .map((k) => '${_encStrict(k)}=${_encStrict(query[k]!)}')
        .join('&');

    final canonicalRequest = [
      'GET',
      _encodePath(path),
      canonicalQuery,
      'host:${endpoint.host}\n',
      'host',
      'UNSIGNED-PAYLOAD',
    ].join('\n');

    final requestHash =
        _hex((await Sha256().hash(utf8.encode(canonicalRequest))).bytes);
    final stringToSign =
        ['AWS4-HMAC-SHA256', amzDate, scope, requestHash].join('\n');
    final signature = _hex(
        await _hmac(await _signingKey(dateStamp), utf8.encode(stringToSign)));

    return '${BlompChatConfig.endpoint}$path?$canonicalQuery'
        '&X-Amz-Signature=$signature';
  }

  static String _encStrict(String v) => Uri.encodeComponent(v)
      .replaceAll('!', '%21')
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29')
      .replaceAll('*', '%2A');

  static Future<List<int>> _signingKey(String dateStamp) async {
    final kDate = await _hmac(
        utf8.encode('AWS4${BlompChatConfig.secretAccessKey}'),
        utf8.encode(dateStamp));
    final kRegion = await _hmac(kDate, utf8.encode(BlompChatConfig.region));
    final kService = await _hmac(kRegion, utf8.encode('s3'));
    return _hmac(kService, utf8.encode('aws4_request'));
  }

  static Future<List<int>> _hmac(List<int> key, List<int> data) async {
    final mac =
        await Hmac.sha256().calculateMac(data, secretKey: SecretKey(key));
    return mac.bytes;
  }

  static String _encodePath(String path) => path
      .split('/')
      .map((s) => s.isEmpty ? s : Uri.encodeComponent(s))
      .join('/');

  static String _amzDate(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}T'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}Z';
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// طلب يرفع الملف دفعة دفعة، فتعكس النسبة ما أُرسل فعلاً.
class _ProgressRequest extends http.BaseRequest {
  _ProgressRequest(super.method, super.url, this.bytes, this.onProgress);

  final Uint8List bytes;
  final void Function(double fraction)? onProgress;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_chunks());
  }

  Stream<List<int>> _chunks() async* {
    const chunk = 16 * 1024;
    for (var start = 0; start < bytes.length; start += chunk) {
      final end =
          start + chunk > bytes.length ? bytes.length : start + chunk;
      yield Uint8List.sublistView(bytes, start, end);
      onProgress?.call(end / bytes.length * 0.99);
    }
  }
}

class ChatBlompException implements Exception {
  final int statusCode;
  final String body;
  const ChatBlompException(this.statusCode, this.body);

  @override
  String toString() => 'Blomp upload failed ($statusCode)';
}
