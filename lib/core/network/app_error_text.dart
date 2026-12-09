import 'api_client.dart';
import 'api_error.dart';

const appGenericError = 'حدث خطأ غير متوقع. حاول مرة أخرى.';

/// The one place that turns any failure into a sentence for the user.
/// Server and connection errors already carry Arabic messages; anything else
/// (a parsing bug, a type error) never shows its technical text.
String appErrorText(Object? error) {
  if (error == null) return appGenericError;
  if (error is ApiError) return _readable(error.message);
  if (error is ApiConnectionException) return _readable(error.message);
  return _readable('$error');
}

final _arabic = RegExp(r'[؀-ۿ]');

String _readable(String value) {
  final cleaned = value
      .replaceFirst(RegExp(r'^(Exception|Bad state|StateError):\s*'), '')
      .trim();
  if (cleaned.isEmpty || cleaned.length > 220 || !_arabic.hasMatch(cleaned)) {
    return appGenericError;
  }
  return cleaned;
}
