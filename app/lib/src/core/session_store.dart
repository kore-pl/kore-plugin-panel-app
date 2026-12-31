import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

/// 会话键按规范化 origin 分区：两台服务器永不共用同一条凭据。
String sessionKey(String origin) => 'kore.session.v1.${originOf(origin)}';

/// 会话存储抽象；只存 cookie 与显示用账号，不存口令或 OTP。
abstract class SessionStore {
  Future<ServerSession?> load(String origin);
  Future<void> save(ServerSession session);
  Future<void> clear(String origin);
}

/// 平台安全存储实现（Android Keystore / Keychain）。
class SecureSessionStore implements SessionStore {
  final FlutterSecureStorage _storage;

  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<ServerSession?> load(String origin) async {
    final raw = await _storage.read(key: sessionKey(origin));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final session = ServerSession.fromJson(decoded);
      if (session.origin != originOf(origin) || session.sessionCookie.isEmpty) {
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(ServerSession session) async {
    final origin = originOf(session.origin);
    final normalized = ServerSession(
      origin: origin,
      sessionCookie: session.sessionCookie,
      csrfCookie: session.csrfCookie,
      username: session.username,
      savedAtEpochSec: session.savedAtEpochSec,
    );
    await _storage.write(
      key: sessionKey(origin),
      value: jsonEncode(normalized.toJson()),
    );
  }

  @override
  Future<void> clear(String origin) async {
    await _storage.delete(key: sessionKey(origin));
  }
}

/// 内存实现（测试注入）。按 sessionKey 分区，断言隔离时可直接读 rawKeys。
class MemorySessionStore implements SessionStore {
  final Map<String, ServerSession> _entries = {};

  Map<String, String> get rawKeys =>
      _entries.map((key, value) => MapEntry(key, value.sessionCookie));

  @override
  Future<ServerSession?> load(String origin) async =>
      _entries[sessionKey(origin)];

  @override
  Future<void> save(ServerSession session) async {
    _entries[sessionKey(session.origin)] = session;
  }

  @override
  Future<void> clear(String origin) async {
    _entries.remove(sessionKey(origin));
  }
}
