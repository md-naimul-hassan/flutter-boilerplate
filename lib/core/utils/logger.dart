import 'package:logger/web.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';
import 'package:flutter/foundation.dart';

import '../../app/constants/api_end_point.dart';

/// Debug-only HTTP logger.
///
/// Request headers are never printed (they carry `Authorization`), and
/// endpoints that send or return credentials (login, OTP, password, token
/// refresh/logout, account) are skipped entirely.
PrettyDioLogger apiLog() {
  // `requestHeader` defaults to false; keep it off so tokens are never printed.
  return PrettyDioLogger(
    filter: (options, _) => !_isSensitive(options.path),
  );
}

bool _isSensitive(String path) {
  final normalized = path.startsWith('/') ? path.substring(1) : path;
  final withoutQuery = normalized.split('?').first;
  return ApiEndPoint.sensitivePaths.contains(withoutQuery);
}

final logger = Logger();

void logDebug(dynamic message) {
  if (!kDebugMode) return;
  logger.d(message);
}

void logInfo(dynamic message) {
  if (!kDebugMode) return;
  logger.i(message);
}

void logWarning(dynamic message) {
  if (!kDebugMode) return;
  logger.w(message);
}

void logError(dynamic message) {
  if (!kDebugMode) return;
  logger.e(message);
}

void logFatal(dynamic message) {
  if (!kDebugMode) return;
  logger.f(message);
}
