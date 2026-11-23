import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_boilerplate/core/network/auth_interceptor.dart';
import 'package:flutter_boilerplate/core/network/session_api.dart';
import 'package:flutter_test/flutter_test.dart';

String jwt({required Duration expiresIn}) {
  String part(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(expiresIn).millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'HS256'})}.${part({'exp': exp})}.sig';
}

/// Answers 401 unless the request carries [validToken].
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.validToken);

  String validToken;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) await requestStream.drain<void>();
    final ok = options.headers['Authorization'] == 'Bearer $validToken';
    return ResponseBody.fromString(
      jsonEncode({'ok': ok}),
      ok ? 200 : 401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class FakeSessionApi extends SessionApi {
  FakeSessionApi(this.result) : super(dio: Dio());

  RefreshedTokens? result;
  int calls = 0;

  @override
  Future<RefreshedTokens?> refresh(String refreshToken) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return result;
  }
}

void main() {
  late Dio dio;
  late FakeAdapter adapter;
  late FakeSessionApi sessionApi;
  late String access;
  late String refresh;
  late int expiredCalls;

  void build({RefreshedTokens? refreshResult}) {
    dio = Dio(BaseOptions(baseUrl: DioBaseUrl.value));
    sessionApi = FakeSessionApi(refreshResult);
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        sessionApi: sessionApi,
        readAccessToken: () => access,
        readRefreshToken: () => refresh,
        saveTokens: (a, r) async {
          access = a;
          if (r != null) refresh = r;
        },
        onSessionExpired: () async {
          expiredCalls++;
          access = '';
          refresh = '';
        },
      ),
    );
    dio.httpClientAdapter = adapter;
  }

  setUp(() {
    access = jwt(expiresIn: const Duration(minutes: -5));
    refresh = jwt(expiresIn: const Duration(days: 7));
    expiredCalls = 0;
  });

  group('onRequest', () {
    test('adds Authorization only for the configured API host', () async {
      adapter = FakeAdapter(access);
      build();

      await dio.get<dynamic>('users');
      await dio
          .get<dynamic>('https://evil.example.com/collect')
          .then<Object?>((r) => r, onError: (Object _) => null);

      expect(adapter.requests[0].headers['Authorization'], 'Bearer $access');
      expect(adapter.requests[1].headers.containsKey('Authorization'), isFalse);
    });

    test(
      'strips a caller-supplied Authorization header on other hosts',
      () async {
        adapter = FakeAdapter('none');
        build();

        await dio
            .get<dynamic>(
              'https://cdn.example.com/x',
              options: Options(headers: {'Authorization': 'Bearer leaked'}),
              // ignore: body_might_complete_normally_catch_error
            )
            .catchError((_) => Response(requestOptions: RequestOptions()));

        expect(
          adapter.requests.single.headers.containsKey('Authorization'),
          isFalse,
        );
      },
    );

    test('sends no Authorization header when the token is empty', () async {
      access = '';
      adapter = FakeAdapter('none');
      build();

      await dio
          .get<dynamic>('privacy-policies')
          .catchError((_) => Response(requestOptions: RequestOptions()));

      expect(
        adapter.requests.single.headers.containsKey('Authorization'),
        isFalse,
      );
    });

    test('keeps multipart Content-Type for FormData', () async {
      adapter = FakeAdapter(access);
      build();

      await dio.post<dynamic>('users', data: FormData.fromMap({'a': 'b'}));

      final type =
          adapter.requests.single.contentType ??
          adapter.requests.single.headers[Headers.contentTypeHeader];
      expect(type.toString(), startsWith('multipart/form-data'));
    });

    test('does not override an existing Content-Type', () async {
      adapter = FakeAdapter(access);
      build();

      await dio.post<dynamic>(
        'users',
        data: 'raw',
        options: Options(headers: {'Content-Type': 'text/plain'}),
      );

      expect(
        adapter.requests.single.headers[Headers.contentTypeHeader],
        'text/plain',
      );
    });
  });

  group('onError (401)', () {
    test('concurrent 401s trigger exactly one refresh and all retry', () async {
      final fresh = jwt(expiresIn: const Duration(minutes: 15));
      adapter = FakeAdapter(fresh);
      build(refreshResult: RefreshedTokens(accessToken: fresh));

      final responses = await Future.wait([
        dio.get<dynamic>('notifications'),
        dio.get<dynamic>('chats'),
        dio.get<dynamic>('messages'),
      ]);

      expect(sessionApi.calls, 1);
      expect(responses.map((r) => r.statusCode), everyElement(200));
      expect(access, fresh);
      expect(expiredCalls, 0);
    });

    test('rotated refresh token is stored', () async {
      final fresh = jwt(expiresIn: const Duration(minutes: 15));
      final rotated = jwt(expiresIn: const Duration(days: 30));
      adapter = FakeAdapter(fresh);
      build(
        refreshResult: RefreshedTokens(
          accessToken: fresh,
          refreshToken: rotated,
        ),
      );

      await dio.get<dynamic>('notifications');

      expect(refresh, rotated);
    });

    test('failed refresh forces logout and surfaces the 401', () async {
      adapter = FakeAdapter('never');
      build();

      await expectLater(
        dio.get<dynamic>('notifications'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(sessionApi.calls, 1);
      expect(expiredCalls, 1);
    });

    test('an expired refreshed access token is rejected', () async {
      final stale = jwt(expiresIn: const Duration(minutes: -1));
      adapter = FakeAdapter(stale);
      build(refreshResult: RefreshedTokens(accessToken: stale));

      await expectLater(
        dio.get<dynamic>('users'),
        throwsA(isA<DioException>()),
      );
      expect(expiredCalls, 1);
    });

    test('retries at most once (no refresh loop)', () async {
      final fresh = jwt(expiresIn: const Duration(minutes: 15));
      // Server keeps rejecting even the refreshed token.
      adapter = FakeAdapter('never');
      build(refreshResult: RefreshedTokens(accessToken: fresh));

      await expectLater(
        dio.get<dynamic>('users'),
        throwsA(isA<DioException>()),
      );

      expect(sessionApi.calls, 1);
      expect(adapter.requests.length, 2); // original + one retry
    });

    test(
      'missing refresh token forces logout without calling the server',
      () async {
        refresh = '';
        adapter = FakeAdapter('never');
        build();

        await expectLater(
          dio.get<dynamic>('users'),
          throwsA(isA<DioException>()),
        );

        expect(sessionApi.calls, 0);
        expect(expiredCalls, 1);
      },
    );

    test('401 from another host is not refreshed', () async {
      adapter = FakeAdapter('never');
      build();

      await expectLater(
        dio.get<dynamic>('https://other.example.com/x'),
        throwsA(isA<DioException>()),
      );

      expect(sessionApi.calls, 0);
      expect(expiredCalls, 0);
    });

    test('FormData request is retried with a fresh body', () async {
      final fresh = jwt(expiresIn: const Duration(minutes: 15));
      adapter = FakeAdapter(fresh);
      build(refreshResult: RefreshedTokens(accessToken: fresh));

      final res = await dio.patch<dynamic>(
        'users',
        data: FormData.fromMap({'fullName': 'A'}),
      );

      expect(res.statusCode, 200);
      expect(adapter.requests.length, 2);
    });
  });
}
