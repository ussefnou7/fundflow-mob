import 'package:dio/dio.dart';

class ApiError implements Exception {
  const ApiError(this.message, {this.code});

  factory ApiError.fromResponse(Response<dynamic> response) {
    final data = response.data;
    final code = data is Map ? data['code']?.toString() : null;
    if (data is Map && data['message'] is String) {
      final message = data['message'] as String;
      if (message.isNotEmpty) return ApiError(message, code: code);
    }
    return ApiError(switch (response.statusCode) {
      401 => 'انتهت جلسة الدخول. سجّل الدخول مرة أخرى.',
      403 => 'ليس لديك صلاحية لعرض هذه البيانات.',
      404 => 'لم يتم العثور على البيانات المطلوبة.',
      409 => 'تغيّرت البيانات. حدّث الصفحة وحاول مرة أخرى.',
      500 ||
      502 ||
      503 ||
      504 => 'السيرفر غير متاح حاليًا. حاول مرة أخرى بعد قليل.',
      _ => 'تعذر إتمام الطلب. حاول مرة أخرى.',
    }, code: code);
  }

  final String message;

  /// The server's refusal code a screen may act on, when it sent one.
  final String? code;

  @override
  String toString() => message;
}

Map<String, dynamic> requireMap(Response<dynamic> response) {
  if (response.statusCode == 200 || response.statusCode == 201) {
    if (response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
  }
  throw ApiError.fromResponse(response);
}

// Returns a read or created list; a write such as recording a حصر answers 201.
List<dynamic> requireList(Response<dynamic> response) {
  final succeeded = response.statusCode == 200 || response.statusCode == 201;
  if (succeeded && response.data is List) {
    return response.data as List<dynamic>;
  }
  throw ApiError.fromResponse(response);
}
