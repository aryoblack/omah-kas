import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../errors/app_exception.dart';
import '../security/secure_storage_service.dart';

class ApiClient {
  final Dio dio;
  final SecureStorageDataSource secureStorage;

  ApiClient({
    required this.dio,
    required this.secureStorage,
  }) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.headers['Accept'] = 'application/json';
          options.headers['Content-Type'] = 'application/json';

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
      ),
    );
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await dio.get<Map<String, dynamic>>(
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
      final response = await dio.post<Map<String, dynamic>>(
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
      final response = await dio.put<Map<String, dynamic>>(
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
      final response = await dio.delete<Map<String, dynamic>>(
        _normalizePath(path),
        options: Options(headers: headers),
      );
      return _unwrapResponse(response);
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

  Map<String, dynamic> _unwrapResponse(Response<Map<String, dynamic>> response) {
    final body = response.data ?? <String, dynamic>{};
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
      message: e.message ?? 'Tidak dapat terhubung ke server Family Finance.',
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

final dioProvider = Provider<Dio>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    dio: ref.watch(dioProvider),
    secureStorage: ref.watch(secureStorageProvider),
  );
});
