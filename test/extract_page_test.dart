import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';

void main() {
  // The filters, the waiting flag and the search reach the server; the page
  // and the total come back from it rather than from counting rows here.
  test('the extracts list asks the server for one filtered page', () async {
    final asked = <Uri>[];
    final repository = ExtractRepository(
      _client(asked, {
        'items': [
          {
            'id': 'extract-1',
            'contractorId': 'c-1',
            'contractorName': 'المقاول أحمد',
            'centerId': 'cc-1',
            'centerName': 'مشروع العاصمة',
            'extractNo': 7,
            'extractDate': '2026-10-26',
            'status': 'APPROVED',
            'version': 1,
            'items': <Object>[],
          },
        ],
        'total': 41,
        'page': 2,
        'size': 20,
      }),
    );

    final found = await repository.page(
      contractorId: 'c-1',
      waiting: true,
      search: '  أحمد ',
      page: 2,
    );

    expect(asked.single.path, '/api/contractor-extracts');
    expect(asked.single.queryParameters, {
      'contractorId': 'c-1',
      'waiting': 'true',
      'q': 'أحمد',
      'page': '2',
      'size': '20',
    });
    expect(found.total, 41);
    expect(found.page, 2);
    expect(found.items.single.extractNo, 7);
  });
}

// A client that records each request and answers it with [body].
ApiClient _client(List<Uri> asked, Object body) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        asked.add(options.uri);
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: body,
          ),
        );
      },
    ),
  );
  return ApiClient(dio: dio, cookieJar: CookieJar());
}
