import 'dart:convert';

import 'package:biometric_storage/biometric_storage.dart';
import 'package:crypto/crypto.dart';

class CachedJson {
  const CachedJson({required this.data, required this.savedAt});

  final Object? data;
  final DateTime savedAt;
}

abstract interface class LastSeenCache {
  void setScope({required String? userId, required String? companyId});

  Future<CachedJson?> read(String key);

  Future<void> write(String key, Object? data);
}

/// Encrypted, non-biometric-gated cache backed by Keychain/Keystore. The app
/// only reads it after authentication; scope hashing keeps users and companies
/// separate without exposing their identifiers in storage names.
class SecureLastSeenCache implements LastSeenCache {
  SecureLastSeenCache({BiometricStorage? storage})
    : _storage = storage ?? BiometricStorage();

  final BiometricStorage _storage;
  String? _scope;

  /// Opened files by storage name: opening one is a platform round trip, so
  /// each is opened once and reused. A failed open is tried again next time.
  final Map<String, Future<BiometricStorageFile>> _files = {};

  @override
  void setScope({required String? userId, required String? companyId}) {
    _scope = userId == null || companyId == null
        ? null
        : sha256.convert(utf8.encode('$userId::$companyId')).toString();
  }

  String? _name(String key) {
    final scope = _scope;
    if (scope == null) return null;
    final digest = sha256.convert(utf8.encode('$scope::$key')).toString();
    return 'fundflow_cache_$digest';
  }

  Future<BiometricStorageFile?> _file(String key) async {
    final name = _name(key);
    if (name == null) return null;
    Future<BiometricStorageFile>? opening;
    try {
      opening = _files[name] ??= _storage.getStorage(
        name,
        options: StorageFileInitOptions(authenticationRequired: false),
      );
      return await opening;
    } catch (_) {
      if (opening != null && identical(_files[name], opening)) {
        _files.remove(name);
      }
      return null;
    }
  }

  @override
  Future<CachedJson?> read(String key) async {
    try {
      final raw = await (await _file(key))?.read();
      if (raw == null || raw.isEmpty) return null;
      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.tryParse(envelope['savedAt']?.toString() ?? '');
      if (savedAt == null) return null;
      return CachedJson(data: envelope['data'], savedAt: savedAt);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? data) async {
    try {
      final file = await _file(key);
      if (file == null) return;
      await file.write(
        jsonEncode({
          'savedAt': DateTime.now().toUtc().toIso8601String(),
          'data': data,
        }),
      );
    } catch (_) {
      // A cache failure must never block live financial data.
    }
  }
}

class MemoryLastSeenCache implements LastSeenCache {
  String? _scope;
  final Map<String, CachedJson> _values = {};

  @override
  void setScope({required String? userId, required String? companyId}) {
    _scope = userId == null || companyId == null ? null : '$userId::$companyId';
  }

  String? _key(String key) => _scope == null ? null : '$_scope::$key';

  @override
  Future<CachedJson?> read(String key) async {
    final scoped = _key(key);
    return scoped == null ? null : _values[scoped];
  }

  @override
  Future<void> write(String key, Object? data) async {
    final scoped = _key(key);
    if (scoped != null) {
      _values[scoped] = CachedJson(data: data, savedAt: DateTime.now().toUtc());
    }
  }
}
