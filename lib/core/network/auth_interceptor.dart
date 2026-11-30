import 'dart:async';

import 'package:dio/dio.dart';

import '../../app/constants/api_end_point.dart';
import '../storage/storage_services.dart';
import '../utils/helpers/token_helper.dart';
import '../utils/logger.dart';
import 'session_api.dart';

/// Adds the access token to API requests and recovers from expired sessions.
///
/// - The token is attached only to [ApiEndPoint.apiHost], never to other hosts.
/// - A 401 triggers at most one refresh per request. Concurrent 401s share a
///   single in-flight refresh.
/// - A failed refresh ends the session through [onSessionExpired].
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._dio,
    SessionApi? sessionApi,
    String Function()? readAccessToken,
    String Function()? readRefreshToken,
    Future<void> Function(String access, String? refresh)? saveTokens,
    Future<void> Function()? onSessionExpired,
  }) : _sessionApi = sessionApi ?? SessionApi(),
       _readAccessToken = readAccessToken ?? (() => LocalStorage.token),
       _readRefreshToken =
           readRefreshToken ?? (() => LocalStorage.refreshToken),
       _saveTokens = saveTokens ?? _saveToLocalStorage,
       _onSessionExpired = onSessionExpired ?? LocalStorage.forceLogout;

  /// Marks a request that has already been retried after a refresh.
  static const retriedKey = 'auth_retried';

  /// Marks a request that must not be retried or refreshed.
  static const skipAuthRefreshKey = 'skip_auth_refresh';

  final Dio _dio;
  final SessionApi _sessionApi;
  final String Function() _readAccessToken;
  final String Function() _readRefreshToken;
  final Future<void> Function(String access, String? refresh) _saveTokens;
  final Future<void> Function() _onSessionExpired;

  /// Shared by every request that hits a 401 while a refresh is running.
  Future<bool>? _refreshing;

  static Future<void> _saveToLocalStorage(String access, String? refresh) =>
      Future.wait([
        LocalStorage.saveToken(access),
        if (refresh != null) LocalStorage.saveRefreshToken(refresh),
      ]);

  static bool _isApiHost(RequestOptions options) =>
      options.uri.host == ApiEndPoint.apiHost;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _readAccessToken();
    if (_isApiHost(options) && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    } else {
      // Never forward a caller-supplied or stale token to another host.
      options.headers.remove('Authorization');
    }

    // Multipart bodies need Dio's generated `multipart/form-data; boundary=`.
    if (options.data is! FormData) {
      options.headers.putIfAbsent(
        Headers.contentTypeHeader,
        () => Headers.jsonContentType,
      );
    }

    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (!_shouldRefresh(err)) return handler.next(err);

    final sentToken = _bearerOf(options);
    final current = _readAccessToken();

    // Another request already refreshed while this one was in flight.
    final alreadyRefreshed =
        current.isNotEmpty && sentToken != null && sentToken != current;

    final ok = alreadyRefreshed || await _refreshOnce();
    if (!ok) return handler.next(err);

    try {
      final response = await _dio.fetch<dynamic>(_retryOptions(options));
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    } catch (e) {
      handler.next(err.copyWith(error: e));
    }
  }

  bool _shouldRefresh(DioException err) {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401) return false;
    if (!_isApiHost(options)) return false;
    if (options.extra[retriedKey] == true) return false;
    if (options.extra[skipAuthRefreshKey] == true) return false;
    final path = options.path;
    if (path.endsWith(ApiEndPoint.refreshToken) ||
        path.endsWith(ApiEndPoint.logout) ||
        path.endsWith(ApiEndPoint.signIn)) {
      return false;
    }
    // A request sent without a token is a real 401, not an expired session.
    return _bearerOf(options) != null;
  }

  static String? _bearerOf(RequestOptions options) {
    final header = options.headers['Authorization'];
    if (header is! String || !header.startsWith('Bearer ')) return null;
    final value = header.substring(7);
    return value.isEmpty ? null : value;
  }

  /// Runs one refresh at a time; concurrent callers await the same result.
  Future<bool> _refreshOnce() {
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _refresh() async {
    final refreshToken = _readRefreshToken();
    if (!TokenHelper.isUsable(refreshToken)) {
      await _expireSession();
      return false;
    }

    final tokens = await _sessionApi.refresh(refreshToken);
    final access = tokens?.accessToken ?? '';
    // A JWT access token must be unexpired; an opaque one is accepted as is.
    if (tokens == null || !TokenHelper.isUsable(access)) {
      await _expireSession();
      return false;
    }

    try {
      await _saveTokens(access, tokens.refreshToken);
      return true;
    } catch (e) {
      logError('Saving refreshed tokens failed: $e');
      await _expireSession();
      return false;
    }
  }

  Future<void> _expireSession() async {
    logWarning('Session expired; signing out');
    try {
      await _onSessionExpired();
    } catch (e) {
      logError('Forced logout failed: $e');
    }
  }

  RequestOptions _retryOptions(RequestOptions options) {
    final data = options.data;
    return options.copyWith(
      // A FormData stream can be sent only once.
      data: data is FormData ? data.clone() : data,
      headers: Map<String, dynamic>.of(options.headers)
        ..remove('Authorization'),
      extra: {...options.extra, retriedKey: true},
    );
  }
}
