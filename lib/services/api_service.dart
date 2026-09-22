import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'app_config.dart';

/// A failed request, carrying the message the server actually sent so screens
/// can show something useful instead of "Exception".
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode = 0, this.code});

  final String message;
  final int statusCode;
  final String? code;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isConflict => statusCode == 409;
  bool get isNetwork => statusCode == 0;

  @override
  String toString() => message;
}

/// Thin HTTP layer.
///
/// The previous version returned the error body as if it were a success for
/// 400/401 and threw a bare Exception for everything else, so an expired token
/// looked identical to a valid response and the app just stopped working.
class ApiService {
  static const Duration timeout = Duration(seconds: 15);

  /// Called when the server rejects the token, so the app can return to login
  /// instead of silently failing every request.
  static void Function()? onUnauthorized;

  static Map<String, String> _headers(String? token) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  static Uri _uri(String endpoint, [Map<String, dynamic>? query]) {
    final path = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final uri = Uri.parse('${AppConfig.serverUrl}$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        ...query.map((k, v) => MapEntry(k, '$v')),
      },
    );
  }

  static Future<dynamic> get(
    String endpoint, {
    String? token,
    Map<String, dynamic>? query,
  }) =>
      _send(() => http.get(_uri(endpoint, query), headers: _headers(token)));

  static Future<dynamic> post(String endpoint, Object? data, {String? token}) =>
      _send(() => http.post(
            _uri(endpoint),
            headers: _headers(token),
            body: jsonEncode(data ?? {}),
          ));

  static Future<dynamic> put(String endpoint, Object? data, {String? token}) =>
      _send(() => http.put(
            _uri(endpoint),
            headers: _headers(token),
            body: jsonEncode(data ?? {}),
          ));

  static Future<dynamic> patch(String endpoint, Object? data, {String? token}) =>
      _send(() => http.patch(
            _uri(endpoint),
            headers: _headers(token),
            body: jsonEncode(data ?? {}),
          ));

  static Future<dynamic> delete(String endpoint, {String? token}) =>
      _send(() => http.delete(_uri(endpoint), headers: _headers(token)));

  /// Raw bytes, for CSV downloads.
  static Future<List<int>> getBytes(
    String endpoint, {
    String? token,
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await http
          .get(_uri(endpoint, query), headers: _headers(token))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      }
      throw _errorFor(response);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _networkError(error);
    }
  }

  static Future<dynamic> _send(Future<http.Response> Function() request) async {
    try {
      final response = await request().timeout(timeout);
      return _process(response);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _networkError(error);
    }
  }

  static ApiException _networkError(Object error) {
    if (error is SocketException) {
      return ApiException(
        'Cannot reach the server at ${AppConfig.serverUrl}.\n'
        'Check that you are on the lab Wi-Fi and that the address is correct.',
      );
    }
    if (error is TimeoutException) {
      return ApiException('The server took too long to respond. Try again.');
    }
    if (error is FormatException) {
      return ApiException('The server sent a response the app could not read.');
    }
    return ApiException('Something went wrong: $error');
  }

  static dynamic _process(http.Response response) {
    dynamic body;
    if (response.body.isNotEmpty) {
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        body = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    final error = _errorFor(response, body);
    if (error.isUnauthorized) {
      onUnauthorized?.call();
    }
    throw error;
  }

  static ApiException _errorFor(http.Response response, [dynamic body]) {
    String message;
    String? code;

    if (body is Map && body['msg'] != null) {
      message = body['msg'].toString();
      code = body['code']?.toString();
    } else {
      message = switch (response.statusCode) {
        400 => 'The server rejected that request.',
        401 => 'Your session has expired. Please log in again.',
        403 => 'You do not have permission to do that.',
        404 => 'Not found on the server.',
        409 => 'That conflicts with something already saved.',
        >= 500 => 'The server hit an error. Try again in a moment.',
        _ => 'Request failed (${response.statusCode}).',
      };
    }

    return ApiException(message, statusCode: response.statusCode, code: code);
  }
}
