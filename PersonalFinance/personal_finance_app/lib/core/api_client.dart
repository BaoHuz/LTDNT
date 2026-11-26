import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import 'session_service.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  const ApiException(this.message, this.statusCode);

  bool get isNetworkError =>
      statusCode == 503 || statusCode == 408 || statusCode == 502;

  @override
  String toString() => message;
}

class ApiClient {
  static const Duration _timeout = Duration(seconds: 4);
  static const String _defaultLanIp = '192.168.1.154';
  static String? _resolvedBaseUrl;
  static Future<String?>? _resolvingFuture;
  static bool _isOffline = false;
  static DateTime? _lastOfflineAt;

  static bool get isOffline => _isOffline;

  static String get baseUrl {
    if (_resolvedBaseUrl != null) return _resolvedBaseUrl!;
    final envUrl = dotenv.env['API_URL']?.trim();
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return 'http://localhost:5221';
    }
    if (envUrl != null && envUrl.isNotEmpty) {
      return envUrl;
    }
    if (!kIsWeb && Platform.isAndroid) return 'http://127.0.0.1:5221';
    return 'http://localhost:5221';
  }

  static List<String> _candidateBaseUrls() {
    final candidates = <String>[];
    void addCandidate(String? url) {
      if (url == null || url.trim().isEmpty) return;
      final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
      if (!candidates.contains(clean)) candidates.add(clean);
    }

    if (_resolvedBaseUrl != null) addCandidate(_resolvedBaseUrl);
    final envUrl = dotenv.env['API_URL']?.trim();

    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      addCandidate('http://localhost:5221');
      addCandidate('http://127.0.0.1:5221');
      addCandidate(envUrl);
      addCandidate('http://$_defaultLanIp:5221');
    } else if (!kIsWeb && Platform.isAndroid) {
      addCandidate('http://127.0.0.1:5221');
      addCandidate('http://localhost:5221');
      addCandidate(envUrl);
      addCandidate('http://$_defaultLanIp:5221');
      addCandidate('http://10.0.2.2:5221');
    } else {
      addCandidate(envUrl);
      addCandidate('http://localhost:5221');
      addCandidate('http://127.0.0.1:5221');
      addCandidate('http://$_defaultLanIp:5221');
    }
    return candidates;
  }

  static Future<String?> resolveBaseUrl({bool force = false}) async {
    if (!force && _resolvedBaseUrl != null) return _resolvedBaseUrl;
    if (!force &&
        _isOffline &&
        _lastOfflineAt != null &&
        DateTime.now().difference(_lastOfflineAt!) < const Duration(seconds: 30)) {
      return null;
    }
    if (_resolvingFuture != null) return _resolvingFuture!;

    final completer = Completer<String?>();
    _resolvingFuture = completer.future;

    final candidates = _candidateBaseUrls();
    var remaining = candidates.length;

    for (final candidate in candidates) {
      unawaited(() async {
        try {
          final uri = Uri.parse('$candidate/health');
          final res = await http
              .get(uri)
              .timeout(const Duration(milliseconds: 1200));
          if (res.statusCode >= 200 && res.statusCode < 300) {
            if (!completer.isCompleted) {
              _resolvedBaseUrl = candidate;
              _isOffline = false;
              debugPrint('[API] ✓ Đã kết nối máy chủ tại: $candidate');
              completer.complete(candidate);
            }
            return;
          }
        } catch (_) {}
        remaining--;
        if (remaining <= 0 && !completer.isCompleted) {
          _isOffline = true;
          _lastOfflineAt = DateTime.now();
          debugPrint(
            '[API] ℹ Không tìm thấy máy chủ (đã rút cáp USB / Offline) -> Chuyển sang lưu trữ trực tiếp trên điện thoại.',
          );
          completer.complete(null);
        }
      }());
    }

    final result = await completer.future;
    _resolvingFuture = null;
    return result;
  }

  static Future<Map<String, String>> _headers({
    bool authenticated = true,
  }) async {
    final headers = <String, String>{
      'content-type': 'application/json; charset=utf-8',
      'accept': 'application/json; charset=utf-8',
    };
    if (authenticated) {
      final token = await SessionService.token;
      if (token != null) headers['authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<dynamic> get(String path) => _sendRequest(
    method: 'GET',
    path: path,
    action: (uri, headers) => http.get(uri, headers: headers),
  );

  static Future<dynamic> post(
    String path,
    Object? body, {
    bool authenticated = true,
  }) => _sendRequest(
    method: 'POST',
    path: path,
    authenticated: authenticated,
    body: body,
    action: (uri, headers) =>
        http.post(uri, headers: headers, body: jsonEncode(body)),
  );

  static Future<dynamic> put(String path, Object? body) => _sendRequest(
    method: 'PUT',
    path: path,
    body: body,
    action: (uri, headers) =>
        http.put(uri, headers: headers, body: jsonEncode(body)),
  );

  static Future<dynamic> delete(String path) => _sendRequest(
    method: 'DELETE',
    path: path,
    action: (uri, headers) => http.delete(uri, headers: headers),
  );

  static Future<dynamic> _sendRequest({
    required String method,
    required String path,
    required Future<http.Response> Function(
      Uri uri,
      Map<String, String> headers,
    )
    action,
    bool authenticated = true,
    Object? body,
  }) async {
    final token = await SessionService.token;
    if (token == 'offline-local-token' && authenticated) {
      throw const ApiException(
        'Đang ở chế độ lưu trữ trên điện thoại (Offline).',
        503,
      );
    }

    final resolved = await resolveBaseUrl();
    if (resolved == null) {
      throw const ApiException(
        'Đang ở chế độ lưu trữ trên điện thoại (Offline).',
        503,
      );
    }

    final headers = await _headers(authenticated: authenticated);
    final uri = Uri.parse('$resolved$path');

    debugPrint('[API] --> $method $uri');
    try {
      final response = await action(uri, headers).timeout(_timeout);
      _isOffline = false;
      final rawText = response.bodyBytes.isNotEmpty
          ? utf8.decode(response.bodyBytes, allowMalformed: true)
          : '';
      debugPrint(
        '[API] <-- $method $uri | Status: ${response.statusCode}',
      );
      return _decode(response, rawText, authenticated: authenticated);
    } on TimeoutException catch (e) {
      debugPrint('[API] !! TIMEOUT $method $uri: $e');
      _resolvedBaseUrl = null;
      _isOffline = true;
      _lastOfflineAt = DateTime.now();
      throw const ApiException(
        'Quá thời gian kết nối máy chủ -> Chuyển sang lưu trữ trên điện thoại.',
        408,
      );
    } on SocketException catch (e) {
      debugPrint('[API] !! SOCKET ERROR $method $uri: $e');
      _resolvedBaseUrl = null;
      _isOffline = true;
      _lastOfflineAt = DateTime.now();
      throw const ApiException(
        'Không có kết nối tới máy chủ -> Chuyển sang lưu trữ trên điện thoại.',
        503,
      );
    } on HttpException catch (e) {
      debugPrint('[API] !! HTTP ERROR $method $uri: $e');
      _resolvedBaseUrl = null;
      _isOffline = true;
      _lastOfflineAt = DateTime.now();
      throw ApiException('Lỗi giao thức HTTP: ${e.message}', 502);
    } on ApiException {
      rethrow;
    } catch (e) {
      _resolvedBaseUrl = null;
      _isOffline = true;
      _lastOfflineAt = DateTime.now();
      throw ApiException('Lỗi kết nối: $e', 503);
    }
  }

  static dynamic _decode(
    http.Response response,
    String decodedText, {
    bool authenticated = true,
  }) {
    dynamic body;
    if (decodedText.isNotEmpty) {
      try {
        body = jsonDecode(decodedText);
      } catch (_) {
        body = decodedText;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    if (response.statusCode == 401 && authenticated) {
      SessionService.clear();
      throw const ApiException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        401,
      );
    }
    final message = body is Map
        ? (body['message'] ?? body['title'] ?? body['error'])?.toString()
        : (decodedText.isNotEmpty ? decodedText : null);
    throw ApiException(
      message ?? 'Lỗi máy chủ (HTTP ${response.statusCode})',
      response.statusCode,
    );
  }
}
