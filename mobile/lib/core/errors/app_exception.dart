class AppException implements Exception {
  final String message;
  final String errorCode;
  final int? statusCode;
  final Map<String, List<String>>? fieldErrors;

  const AppException({
    required this.message,
    this.errorCode = 'APP_ERROR',
    this.statusCode,
    this.fieldErrors,
  });

  @override
  String toString() => message;
}
