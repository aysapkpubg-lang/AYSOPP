import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import '../config/blomp_config.dart';

/// رفع ملف إلى Blomp وتوليد روابط قراءة موقّعة، عبر واجهة S3 مع توقيع AWS Signature V4 يدوياً.
/// لا تُضاف أي حزمة جديدة: يعتمد على http و cryptography الموجودتين أصلاً.
class BlompUploader {
  BlompUploader._();

  /// يرفع [bytes] إلى [key] داخل الـ bucket، ويعيد الرابط المسار (بدون توقيع).
  static Future<String> upload({
    required String key,
    required Uint8List bytes,
    required String contentType,
    void Function(double fraction)? onProgress,
  }) async {
    final endpoint = Uri.parse(BlompConfig.endpoint);
    final path = '/${BlompConfig.bucket}/$key';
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

    final scope = '$dateStamp/${BlompConfig.region}/s3/aws4_request';
    final requestHash =
        _hex((await Sha256().hash(utf8.encode(canonicalRequest))).bytes);
    final stringToSign =
        ['AWS4-HMAC-SHA256', amzDate, scope, requestHash].join('\n');

    final signature = _hex(
        await _hmac(await _signingKey(dateStamp), utf8.encode(stringToSign)));

    headers['authorization'] =
        'AWS4-HMAC-SHA256 Credential=${BlompConfig.accessKeyId}/$scope, '
        'SignedHeaders=$signedHeaders, Signature=$signature';

    final url = '${BlompConfig.endpoint}$path';
    final request = http.StreamedRequest('PUT', Uri.parse(url))
      ..headers.addAll(headers)
      ..contentLength = bytes.length;

    final client = http.Client();
    try {
      final responseFuture =
          client.send(request).timeout(const Duration(minutes: 5));

      // إرسال الملف على دفعات لحساب نسبة التقدم
      const chunk = 64 * 1024;
      var sent = 0;
      while (sent < bytes.length) {
        final end = (sent + chunk) > bytes.length ? bytes.length : sent + chunk;
        request.sink.add(bytes.sublist(sent, end));
        sent = end;
        onProgress?.call(sent / bytes.length);
      }
      await request.sink.close();

      final streamed = await responseFuture;
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw BlompException(res.statusCode, res.body);
      }
      return url;
    } finally {
      client.close();
    }
  }

  /// رابط قراءة موقّع لملف خاص. [expiresSeconds] لا يتجاوز 604800 (أسبوع) في SigV4.
  static Future<String> presignGet(String key,
      {int expiresSeconds = 3600}) async {
    final endpoint = Uri.parse(BlompConfig.endpoint);
    final path = '/${BlompConfig.bucket}/$key';
    final amzDate = _amzDate(DateTime.now().toUtc());
    final dateStamp = amzDate.substring(0, 8);
    final scope = '$dateStamp/${BlompConfig.region}/s3/aws4_request';

    final query = <String, String>{
      'X-Amz-Algorithm': 'AWS4-HMAC-SHA256',
      'X-Amz-Credential': '${BlompConfig.accessKeyId}/$scope',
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

    return '${BlompConfig.endpoint}$path?$canonicalQuery'
        '&X-Amz-Signature=$signature';
  }

  /// ترميز صارم وفق RFC 3986 كما يتطلبه توقيع S3.
  static String _encStrict(String v) => Uri.encodeComponent(v)
      .replaceAll('!', '%21')
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29')
      .replaceAll('*', '%2A');

  static Future<List<int>> _signingKey(String dateStamp) async {
    final kDate = await _hmac(
        utf8.encode('AWS4${BlompConfig.secretAccessKey}'), utf8.encode(dateStamp));
    final kRegion = await _hmac(kDate, utf8.encode(BlompConfig.region));
    final kService = await _hmac(kRegion, utf8.encode('s3'));
    return _hmac(kService, utf8.encode('aws4_request'));
  }

  static Future<List<int>> _hmac(List<int> key, List<int> data) async {
    final mac = await Hmac.sha256()
        .calculateMac(data, secretKey: SecretKey(key));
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

class BlompException implements Exception {
  final int statusCode;
  final String body;
  const BlompException(this.statusCode, this.body);

  @override
  String toString() => 'Blomp upload failed ($statusCode)';
}
