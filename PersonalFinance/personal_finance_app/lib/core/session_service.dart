import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionService {
  static const _storage = FlutterSecureStorage();
  static Future<void> save({
    required String token,
    required String email,
    required String name,
    required int role,
  }) async {
    await Future.wait([
      _storage.write(key: 'token', value: token),
      _storage.write(key: 'email', value: email),
      _storage.write(key: 'name', value: name),
      _storage.write(key: 'role', value: role.toString()),
    ]);
  }

  static Future<String?> get token => _storage.read(key: 'token');
  static Future<String?> get email => _storage.read(key: 'email');
  static Future<String?> get name => _storage.read(key: 'name');
  static Future<int> get role async =>
      int.tryParse(await _storage.read(key: 'role') ?? '') ?? 1;
  static Future<void> clear() => _storage.deleteAll();
}
