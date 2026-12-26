import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/settings/data/settings_repository.dart';

void main() {
  // The page's lines and both balances come from the server's own names.
  test(
    'the client statement reads one page with its opening and closing balance',
    () async {
      final asked = <Uri>[];
      final repository = SettingsRepository(
        _client(asked, {
          'items': [
            {
              'date': '2026-10-26',
              'kind': 'CONTRACTOR_EXTRACT',
              'documentId': 'extract-1',
              'reference': '7',
              'description': 'أعمال المحارة',
              'party': 'المقاول أحمد',
              'charge': '67000.00',
              'credit': '0',
              'balance': '42000.00',
            },
          ],
          'total': 51,
          'page': 1,
          'size': 50,
          'openingBalance': '-25000.00',
          'closingBalance': '42000.00',
        }),
      );

      final statement = await repository.clientStatement('center-1', page: 1);

      expect(
        asked.single.path,
        '/api/settings/cost-centers/center-1/client-statement',
      );
      expect(asked.single.queryParameters, {'page': '1', 'size': '50'});
      expect(statement.lines.total, 51);
      expect(statement.lines.items.single.balance, '42000.00');
      expect(statement.openingBalance, '-25000.00');
      expect(statement.closingBalance, '42000.00');
    },
  );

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
      'summary': 'true',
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
