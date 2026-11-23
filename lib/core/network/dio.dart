import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../utils/logger.dart';
import 'auth_interceptor.dart';
import 'session_api.dart';

class DioConfig {
  DioConfig._();

  static Dio create() {
    final dio = Dio(
      BaseOptions(
        baseUrl: DioBaseUrl.value,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );

    dio.interceptors.addAll([
      AuthInterceptor(dio: dio),
      if (kDebugMode) apiLog(),
    ]);

    return dio;
  }
}
