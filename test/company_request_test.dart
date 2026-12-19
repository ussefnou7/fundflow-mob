import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';

// Record outgoing headers at the transport boundary without a live company session.
void main() {
  late ApiClient client;
  late List<RequestOptions> sent;
  late Completer<void> csrfStarted;
  late Completer<void> releaseCsrf;

  setUp(() {
    sent = [];
    csrfStarted = Completer<void>();
    releaseCsrf = Completer<void>();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    client = ApiClient(dio: dio, cookieJar: CookieJar())..companyId = 'first';
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          sent.add(options);
          if (options.path.endsWith('/csrf')) {
            csrfStarted.complete();
            await releaseCsrf.future;
          }
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'headerName': 'X-CSRF', 'token': 'token'},
            ),
          );
        },
      ),
    );
  });

  // Check ordinary writes as well as financial requests with idempotency keys.
  test(
    'workspace reads and edits send the company, session routes do not',
    () async {
      releaseCsrf.complete();
      await client.get('/auth/me');
      await client.get('/organization/context');
      await client.postJson('/organization/context/company', {
        'companyId': 'next',
      });
      expect(
        sent.every((request) => !request.headers.containsKey('X-Company-Id')),
        isTrue,
      );
      sent.clear();
      await client.get('/treasuries');
      await client.postJson('/settings/units', {});
      await client.putJson('/settings/units/1', {});
      await client.patchJson('/settings/units/1', {});
      await client.delete('/settings/units/1');
      expect(sent, hasLength(5));
      expect(
        sent.map((request) => request.headers['X-Company-Id']),
        everyElement('first'),
      );
    },
  );

  // A switch during CSRF loading must not retarget a pending edit.
  test('changing company during CSRF cancels the write', () async {
    final pending = client.putJson('/settings/units/1', {});
    await csrfStarted.future;
    client.companyId = 'second';
    releaseCsrf.complete();
    await expectLater(pending, throwsA(isA<ApiConnectionException>()));
    expect(sent.map((request) => request.path), ['/api/auth/csrf']);
  });
}
