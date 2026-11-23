import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/router.dart';
import '../models/user_model.dart';
import '../network/session_api.dart';
import '../services/socket/socket_service.dart';
import '../utils/helpers/token_helper.dart';
import '../utils/logger.dart';
import 'storage_keys.dart';

class LocalStorage {
  LocalStorage._();

  /// SharedPreferences instance (non-sensitive data only, e.g. the profile).
  static SharedPreferences? _preferences;

  /// Credentials live only in the platform keystore/keychain.
  ///
  /// - Android: AES-GCM data encrypted with a Keystore-held key. Crash-safe
  ///   migration backups are enabled for cipher upgrades, and the storage
  ///   files are excluded from Auto Backup / device transfer (see
  ///   `android/app/src/main/res/xml/`), because Keystore keys cannot be
  ///   restored on another device.
  /// - iOS: Keychain item readable after first unlock and never migrated to
  ///   another device through backups.
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(migrateWithBackup: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static SessionApi _sessionApi = SessionApi();

  /// Replaces the session API (tests only).
  static set sessionApi(SessionApi api) => _sessionApi = api;

  static String token = '';
  static String refreshToken = '';
  static UserModel _user = UserModel.empty;
  static bool _loggingOut = false;

  /// Get current user
  static UserModel get user => _user;

  /// Logged in only while the session can still be used: an unexpired access
  /// token, or an unexpired refresh token that can obtain a new one.
  static bool get isLogin =>
      TokenHelper.isValidJwt(token) || TokenHelper.isUsable(refreshToken);

  /// Initialize storage (call once in main)
  static Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    await _loadAllData();
  }

  /// Get storage instance
  static SharedPreferences get _storage => _preferences!;

  /// Load all saved data
  static Future<void> _loadAllData() async {
    await _migrateLegacyTokens();

    token = await _readSecure(LocalStorageKeys.token);
    refreshToken = await _readSecure(LocalStorageKeys.refreshToken);

    final userString = _storage.getString(LocalStorageKeys.user);

    if (userString != null) {
      _user = UserModel.fromJson(jsonDecode(userString));
    }

    logInfo('Session loaded (logged in: $isLogin)');
  }

  /// Earlier versions kept tokens in SharedPreferences. Move them to secure
  /// storage once and delete the plaintext copies.
  static Future<void> _migrateLegacyTokens() async {
    for (final key in [LocalStorageKeys.token, LocalStorageKeys.refreshToken]) {
      final legacy = _storage.getString(key);
      if (legacy == null) continue;
      if (legacy.isNotEmpty && (await _readSecure(key)).isEmpty) {
        await _secureStorage.write(key: key, value: legacy);
      }
      await _storage.remove(key);
    }
  }

  static Future<String> _readSecure(String key) async {
    try {
      return await _secureStorage.read(key: key) ?? '';
    } catch (e) {
      logError('Secure storage read failed for "$key": $e');
      return '';
    }
  }

  /// Save token
  static Future<void> saveToken(String? value) async {
    if (value == null || value.isEmpty) {
      logWarning('Ignored empty access token');
      return;
    }
    token = value;
    await _secureStorage.write(key: LocalStorageKeys.token, value: value);
  }

  /// Save refresh token
  static Future<void> saveRefreshToken(String? value) async {
    if (value == null || value.isEmpty) {
      logWarning('Ignored empty refresh token');
      return;
    }
    refreshToken = value;
    await _secureStorage.write(
      key: LocalStorageKeys.refreshToken,
      value: value,
    );
  }

  /// Save full user model
  static Future<void> saveUser(Map<String, dynamic>? json) async {
    _user = UserModel.fromJson(json);
    await _storage.setString(LocalStorageKeys.user, jsonEncode(_user.toMap()));
  }

  /// Remove all session data. Memory is cleared first so nothing can use the
  /// old credentials even if a storage call fails.
  static Future<void> clear() async {
    token = '';
    refreshToken = '';
    _user = UserModel.empty;
    try {
      await Future.wait([
        _secureStorage.delete(key: LocalStorageKeys.token),
        _secureStorage.delete(key: LocalStorageKeys.refreshToken),
      ]);
    } catch (e) {
      logError('Secure storage delete failed: $e');
    }
    await _storage.clear();
  }

  /// Logout user: revoke the session on the server, then clear local
  /// credentials (always, even if revocation fails), disconnect the socket
  /// and return to sign-in.
  ///
  /// Pass [revoke] `false` when the credentials are already known to be
  /// invalid (e.g. a failed refresh).
  static Future<void> logout({bool revoke = true}) async {
    if (_loggingOut) return;
    _loggingOut = true;
    try {
      final access = token;
      final refresh = refreshToken;
      SocketService.disconnect();
      if (revoke) {
        try {
          await _sessionApi.revoke(accessToken: access, refreshToken: refresh);
        } catch (e) {
          logWarning('Server-side revocation failed: $e');
        }
      }
      await clear();
      AppNavigator.go(AppRoutes.signIn);
    } finally {
      _loggingOut = false;
    }
  }

  /// Ends a session the server no longer accepts.
  static Future<void> forceLogout() => logout(revoke: false);
}
