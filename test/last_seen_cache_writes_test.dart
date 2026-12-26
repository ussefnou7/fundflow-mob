import 'package:biometric_storage/biometric_storage.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/cache/last_seen_cache.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/treasury/data/treasury_repository.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';

void main() {
  group('only the opening page is saved for the next first paint', () {
    test('treasury movements: page 0 without a status filter', () async {
      final cache = _RecordingCache();
      final repository = TreasuryRepository(
        _client({'items': <Object>[], 'total': 0}),
        cache: cache,
      );

      await repository.movements(treasuryId: 't-1');
      await repository.movements(treasuryId: 't-1', page: 1);
      await repository.movements(treasuryId: 't-1', status: 'PENDING');

      expect(cache.written, [
        'treasury-movements::treasuryId=t-1&page=0&size=20',
      ]);
      expect(await repository.cachedMovements(treasuryId: 't-1'), isNotNull);
    });

    test('workflow inbox: page 0 of the approval stage', () async {
      final cache = _RecordingCache();
      final repository = WorkflowRepository(
        _client({'items': <Object>[], 'total': 0}),
        cache: cache,
      );

      await repository.inbox();
      await repository.inbox(page: 2);
      await repository.inbox(all: true);

      expect(cache.written, [
        'workflow-inbox::stage=APPROVAL&all=false&page=0&size=20',
      ]);
      expect(await repository.cachedInbox(), isNotNull);
    });

    test('contractor extracts: the plain opening page only', () async {
      final cache = _RecordingCache();
      final repository = ExtractRepository(
        _client({'items': <Object>[], 'total': 0, 'page': 0, 'size': 20}),
        cache: cache,
      );

      await repository.page();
      await repository.page(page: 1);
      await repository.page(contractorId: 'c-1');
      await repository.page(waiting: true);
      await repository.page(search: 'أحمد');

      expect(cache.written, ['extracts::summary=true&page=0&size=20']);
      expect(await repository.cachedOpeningPage(), isNotNull);
    });
  });

  test('the secure cache opens each storage file once and reuses it', () async {
    final storage = _FakeBiometricStorage();
    final cache = SecureLastSeenCache(storage: storage)
      ..setScope(userId: 'user-1', companyId: 'company-1');

    await cache.write('dashboard', {'value': 1});
    expect((await cache.read('dashboard'))?.data, {'value': 1});
    await cache.write('dashboard', {'value': 2});
    expect((await cache.read('dashboard'))?.data, {'value': 2});
    await cache.read('treasuries');

    expect(storage.opened, 2);

    // A failed open is not remembered; the next call tries again.
    storage.failOpen = true;
    expect(await cache.read('other'), isNull);
    storage.failOpen = false;
    await cache.write('other', 1);
    expect((await cache.read('other'))?.data, 1);
    expect(storage.opened, 4);
  });
}

ApiClient _client(Object body) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response<dynamic>(requestOptions: options, statusCode: 200, data: body),
      ),
    ),
  );
  return ApiClient(dio: dio, cookieJar: CookieJar());
}

class _RecordingCache extends MemoryLastSeenCache {
  _RecordingCache() {
    setScope(userId: 'user-1', companyId: 'company-1');
  }

  final written = <String>[];

  @override
  Future<void> write(String key, Object? data) {
    written.add(key);
    return super.write(key, data);
  }
}

class _FakeBiometricStorage extends BiometricStorage {
  _FakeBiometricStorage() : super.create();

  final _files = <String, String>{};
  int opened = 0;
  bool failOpen = false;

  @override
  Future<BiometricStorageFile> getStorage(
    String name, {
    StorageFileInitOptions? options,
    bool forceInit = false,
    PromptInfo promptInfo = PromptInfo.defaultValues,
  }) async {
    opened++;
    if (failOpen) throw StateError('keystore unavailable');
    return BiometricStorageFile(this, name, promptInfo);
  }

  @override
  Future<String?> read(String name, PromptInfo promptInfo) async =>
      _files[name];

  @override
  Future<void> write(
    String name,
    String content,
    PromptInfo promptInfo,
  ) async => _files[name] = content;

  @override
  Future<bool?> delete(String name, PromptInfo promptInfo) async =>
      _files.remove(name) != null;

  @override
  Future<CanAuthenticateResponse> canAuthenticate() async =>
      CanAuthenticateResponse.success;

  @override
  Future<bool> linuxCheckAppArmorError() async => false;
}
