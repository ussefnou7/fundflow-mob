import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_error.dart';

// Builds a server answer with the given status and body.
Response<dynamic> _response(int status, dynamic data) => Response<dynamic>(
  requestOptions: RequestOptions(path: '/test'),
  statusCode: status,
  data: data,
);

void main() {
  // A recorded حصر answers 201 with its rows; the app must not show an error.
  test('accepts a created list answered with 201', () {
    expect(requireList(_response(201, [1, 2])), [1, 2]);
  });

  // An ordinary read still works.
  test('accepts a list answered with 200', () {
    expect(requireList(_response(200, <dynamic>[])), isEmpty);
  });

  // A refusal still reaches the user with the server's message.
  test('throws the server message on a refusal', () {
    expect(
      () => requireList(_response(409, {'message': 'مرفوض'})),
      throwsA(isA<ApiError>().having((e) => e.message, 'message', 'مرفوض')),
    );
  });
}
