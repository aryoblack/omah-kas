import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../errors/app_exception.dart';
import '../security/secure_storage_service.dart';

class ApiClient {
  final Dio dio;
  final SecureStorageDataSource secureStorage;
  final void Function()? onUnauthorized;

  ApiClient({
    required this.dio,
    required this.secureStorage,
    this.onUnauthorized,
  }) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.headers['Accept'] = 'application/json';
          if (options.data is! FormData) {
            options.headers['Content-Type'] = 'application/json';
          }

          final token = await secureStorage.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }

          final activeFamilyId = await secureStorage.getActiveFamilyId();
          if (activeFamilyId != null &&
              activeFamilyId.isNotEmpty &&
              !options.headers.containsKey('X-Family-ID')) {
            options.headers['X-Family-ID'] = activeFamilyId;
          }

          final deviceId = await secureStorage.getOrCreateDeviceId();
          options.headers['X-Device-ID'] = deviceId;

          final method = options.method.toUpperCase();
          if ((method == 'POST' || method == 'PUT' || method == 'DELETE') &&
              !options.headers.containsKey('X-Idempotency-Key')) {
            options.headers['X-Idempotency-Key'] = const Uuid().v7();
          }

          handler.next(options);
        },
        onError: (error, handler) async {
          final statusCode = error.response?.statusCode;
          final path = error.requestOptions.path;
          final isAuthEndpoint = path.contains('auth/login') ||
              path.contains('auth/register') ||
              path.contains('auth/forgot-password') ||
              path.contains('auth/reset-password');
          if (statusCode == 401 && !isAuthEndpoint) {
            await secureStorage.clearAccessToken();
            await secureStorage.clearActiveFamilyId();
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.get<dynamic>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: Options(headers: headers),
      );
      return _unwrapResponse(response);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        _normalizePath(path),
        data: data,
        options: Options(headers: headers),
      );
      return _unwrapResponse(response);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.put<dynamic>(
        _normalizePath(path),
        data: data,
        options: Options(headers: headers),
      );
      return _unwrapResponse(response);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.delete<dynamic>(
        _normalizePath(path),
        options: Options(headers: headers),
      );
      return _unwrapResponse(response);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String fieldName,
    required String filePath,
    String? fileName,
  }) async {
    try {
      final formData = FormData.fromMap({
        fieldName: await MultipartFile.fromFile(
          filePath,
          filename: fileName,
        ),
      });
      final response = await dio.post<dynamic>(
        _normalizePath(path),
        data: formData,
      );
      return _unwrapResponse(response);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<List<int>> downloadBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await dio.get<List<int>>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: Options(responseType: ResponseType.bytes),
      );
      return response.data ?? const <int>[];
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  String _normalizePath(String path) {
    final trimmed = path.trim();
    if (trimmed.startsWith('/')) {
      return trimmed.substring(1);
    }
    return trimmed;
  }

  Map<String, dynamic> _unwrapResponse(Response<dynamic> response) {
    final raw = response.data;
    if (raw is! Map) {
      final isHtml = raw is String &&
          (raw.contains('<html') || raw.contains('<!DOCTYPE'));
      throw AppException(
        message: isHtml
            ? 'Server mengembalikan halaman keamanan/HTML, bukan respons API JSON. Pastikan proteksi bot/firewall hosting tidak memblokir endpoint /api.'
            : 'Format respons server tidak valid.',
        errorCode: isHtml ? 'NON_JSON_SERVER_RESPONSE' : 'INVALID_RESPONSE',
        statusCode: response.statusCode,
      );
    }
    final body = Map<String, dynamic>.from(raw);
    if (body['success'] == false) {
      throw AppException(
        message: (body['message'] as String?) ?? 'Permintaan gagal diproses.',
        errorCode: (body['error_code'] as String?) ?? 'API_ERROR',
        statusCode: response.statusCode,
        fieldErrors: _parseErrorsMap(body['errors']),
      );
    }
    return body;
  }

  AppException _mapDioException(DioException e) {
    final statusCode = e.response?.statusCode;
    final data = e.response?.data;

    if (data is Map<String, dynamic>) {
      return AppException(
        message: (data['message'] as String?) ??
            'Terjadi kesalahan saat menghubungi server.',
        errorCode: (data['error_code'] as String?) ?? 'HTTP_$statusCode',
        statusCode: statusCode,
        fieldErrors: _parseErrorsMap(data['errors']),
      );
    }

    return AppException(
      message: e.message ?? 'Tidak dapat terhubung ke server OmahKas.',
      errorCode: 'NETWORK_ERROR',
      statusCode: statusCode,
    );
  }

  Map<String, List<String>>? _parseErrorsMap(dynamic rawErrors) {
    if (rawErrors is! Map) {
      return null;
    }
    final result = <String, List<String>>{};
    rawErrors.forEach((key, value) {
      if (value is List) {
        result[key.toString()] = value.map((e) => e.toString()).toList();
      } else if (value != null) {
        result[key.toString()] = [value.toString()];
      }
    });
    return result;
  }
}

final apiBaseUrlProvider = Provider<String>((ref) {
  const raw = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:81/family-finance/backend/public/api/v1/',
  );
  return raw.endsWith('/') ? raw : '$raw/';
});

final offlineBuildProvider = FutureProvider<bool>((ref) async {
  try {
    return await const MethodChannel('id.familyfinance.family_finance/updater')
            .invokeMethod<bool>('isOfflineBuild') ??
        false;
  } catch (_) {
    return false;
  }
});
final isOfflineBuildProvider = Provider<bool>((ref) {
  final state = ref.watch(offlineBuildProvider);
  return switch (state) {
    AsyncData(:final value) => value,
    _ => false,
  };
});

final dioProvider = Provider<Dio>((ref) {
  ref.watch(offlineBuildProvider);
  final offline = ref.watch(isOfflineBuildProvider);
  if (offline) {
    return Dio(BaseOptions(
      connectTimeout: const Duration(milliseconds: 1),
      receiveTimeout: const Duration(milliseconds: 1),
      sendTimeout: const Duration(milliseconds: 1),
      extra: {'offlineBuild': true},
    ))..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
        message: 'Jaringan dinonaktifkan pada versi offline.',
      ));
    }));
  }
  final baseUrl = ref.watch(apiBaseUrlProvider);
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );
});

final sessionExpiredControllerProvider =
    Provider<StreamController<void>>((ref) {
  final controller = StreamController<void>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final sessionExpired = ref.watch(sessionExpiredControllerProvider);
  return ApiClient(
    dio: ref.watch(dioProvider),
    secureStorage: ref.watch(secureStorageProvider),
    onUnauthorized: () {
      if (!sessionExpired.isClosed) {
        sessionExpired.add(null);
      }
    },
  );
});
