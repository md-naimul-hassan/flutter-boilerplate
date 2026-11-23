import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_boilerplate/core/network/session_api.dart';
import 'package:flutter_boilerplate/core/storage/storage_keys.dart';
import 'package:flutter_boilerplate/core/storage/storage_services.dart';
import 'package:flutter_boilerplate/core/utils/helpers/token_helper.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String jwt(Duration expiresIn) {
  String part(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(expiresIn).millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'HS256'})}.${part({'exp': exp})}.sig';
}

class RecordingSessionApi extends SessionApi {
  RecordingSessionApi({this.fail = false}) : super(dio: Dio());

  final bool fail;
  int revokeCalls = 0;
  String? revokedAccess;

  @override
  Future<void> revoke({
    required String accessToken,
    required String refreshToken,
  }) async {
    revokeCalls++;
    revokedAccess = accessToken;
    if (fail) throw Exception('network down');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TokenHelper', () {
    test('valid / expired / malformed JWTs', () {
      expect(TokenHelper.isValidJwt(jwt(const Duration(minutes: 10))), isTrue);
      expect(TokenHelper.isValidJwt(jwt(const Duration(minutes: -1))), isFalse);
      expect(TokenHelper.isValidJwt('a.b.c'), isFalse);
      expect(TokenHelper.isValidJwt('opaque'), isFalse);
      expect(TokenHelper.isValidJwt(''), isFalse);
    });

    test('treats tokens inside the clock-skew window as expired', () {
      expect(TokenHelper.isValidJwt(jwt(const Duration(seconds: 10))), isFalse);
    });

    test('isUsable accepts opaque tokens but not expired JWTs', () {
      expect(TokenHelper.isUsable('opaque-refresh'), isTrue);
      expect(TokenHelper.isUsable(jwt(const Duration(minutes: -1))), isFalse);
      expect(TokenHelper.isUsable(''), isFalse);
    });
  });

  group('LocalStorage', () {
    test(
      'migrates legacy SharedPreferences tokens into secure storage',
      () async {
        final access = jwt(const Duration(minutes: 10));
        SharedPreferences.setMockInitialValues({
          LocalStorageKeys.token: access,
          LocalStorageKeys.refreshToken: 'r1',
        });
        FlutterSecureStorage.setMockInitialValues({});

        await LocalStorage.init();
        final prefs = await SharedPreferences.getInstance();

        expect(LocalStorage.token, access);
        expect(LocalStorage.refreshToken, 'r1');
        expect(prefs.containsKey(LocalStorageKeys.token), isFalse);
        expect(prefs.containsKey(LocalStorageKeys.refreshToken), isFalse);
        expect(
          await const FlutterSecureStorage().read(key: LocalStorageKeys.token),
          access,
        );
      },
    );

    test('saveToken writes to secure storage, not SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await LocalStorage.init();

      final access = jwt(const Duration(minutes: 10));
      await LocalStorage.saveToken(access);
      await LocalStorage.saveRefreshToken('r2');
      final prefs = await SharedPreferences.getInstance();

      expect(prefs.getKeys(), isNot(contains(LocalStorageKeys.token)));
      expect(
        await const FlutterSecureStorage().read(key: LocalStorageKeys.token),
        access,
      );
    });

    test('isLogin follows expiry, not presence', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await LocalStorage.init();

      LocalStorage.token = jwt(const Duration(minutes: -5));
      LocalStorage.refreshToken = jwt(const Duration(minutes: -5));
      expect(LocalStorage.isLogin, isFalse);

      LocalStorage.refreshToken = jwt(const Duration(days: 1));
      expect(LocalStorage.isLogin, isTrue);

      LocalStorage.token = jwt(const Duration(minutes: 5));
      LocalStorage.refreshToken = '';
      expect(LocalStorage.isLogin, isTrue);

      LocalStorage.token = 'not-a-jwt';
      expect(LocalStorage.isLogin, isFalse);
    });

    test('logout revokes on the server and clears credentials', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await LocalStorage.init();
      final access = jwt(const Duration(minutes: 10));
      await LocalStorage.saveToken(access);
      await LocalStorage.saveRefreshToken('r3');
      final api = RecordingSessionApi();
      LocalStorage.sessionApi = api;

      await LocalStorage.logout();

      expect(api.revokeCalls, 1);
      expect(api.revokedAccess, access);
      expect(LocalStorage.token, isEmpty);
      expect(LocalStorage.refreshToken, isEmpty);
      expect(
        await const FlutterSecureStorage().read(key: LocalStorageKeys.token),
        isNull,
      );
    });

    test('logout clears credentials even when revocation fails', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await LocalStorage.init();
      await LocalStorage.saveToken(jwt(const Duration(minutes: 10)));
      await LocalStorage.saveRefreshToken('r4');
      LocalStorage.sessionApi = RecordingSessionApi(fail: true);

      await LocalStorage.logout();

      expect(LocalStorage.token, isEmpty);
      expect(
        await const FlutterSecureStorage().read(
          key: LocalStorageKeys.refreshToken,
        ),
        isNull,
      );
    });

    test('forceLogout does not call the revocation endpoint', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await LocalStorage.init();
      await LocalStorage.saveToken(jwt(const Duration(minutes: 10)));
      final api = RecordingSessionApi();
      LocalStorage.sessionApi = api;

      await LocalStorage.forceLogout();

      expect(api.revokeCalls, 0);
      expect(LocalStorage.token, isEmpty);
    });
  });
}
