import 'package:dio/dio.dart';

import '../../app/constants/api_end_point.dart';

/// Tokens returned by a successful refresh.
class RefreshedTokens {
  const RefreshedTokens({required this.accessToken, this.refreshToken});

  final String accessToken;

  /// `null` when the server does not rotate the refresh token.
  final String? refreshToken;
}

/// Token refresh and revocation calls.
///
/// Uses its own [Dio] with no interceptors, so a refresh can never trigger
/// another refresh (no 401 loop) and credentials are never logged.
class SessionApi {
  SessionApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: DioBaseUrl.value,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 15),
              contentType: Headers.jsonContentType,
            ),
          );

  final Dio _dio;

  /// Exchanges [refreshToken] for a new access token.
  ///
  /// Returns `null` when the server rejects the refresh token or the response
  /// does not contain an access token.
  Future<RefreshedTokens?> refresh(String refreshToken) async {
    try {
      final response = await _dio.post<dynamic>(
        ApiEndPoint.refreshToken,
        data: {'refreshToken': refreshToken},
      );
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final source = data is Map ? data : body;
      if (source is! Map) return null;

      final access = source['accessToken'];
      if (access is! String || access.isEmpty) return null;
      final refresh = source['refreshToken'];
      return RefreshedTokens(
        accessToken: access,
        refreshToken: refresh is String && refresh.isNotEmpty ? refresh : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Asks the server to revoke the session. Never throws: logout must still
  /// clear local credentials when the network or server fails.
  Future<void> revoke({
    required String accessToken,
    required String refreshToken,
  }) async {
    if (accessToken.isEmpty && refreshToken.isEmpty) return;
    try {
      await _dio.post<dynamic>(
        ApiEndPoint.logout,
        data: {if (refreshToken.isNotEmpty) 'refreshToken': refreshToken},
        options: Options(
          headers: {
            if (accessToken.isNotEmpty) 'Authorization': 'Bearer $accessToken',
          },
        ),
      );
    } catch (_) {
      // Ignored on purpose; the caller clears local state regardless.
    }
  }
}

/// Dio joins `baseUrl + path` by plain concatenation, so the base must end
/// with `/` for relative endpoints such as `auth/login` to resolve correctly.
class DioBaseUrl {
  DioBaseUrl._();

  static String get value => ApiEndPoint.baseUrl.endsWith('/')
      ? ApiEndPoint.baseUrl
      : '${ApiEndPoint.baseUrl}/';
}
