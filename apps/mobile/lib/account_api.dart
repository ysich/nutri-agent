import 'dart:convert';

import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import 'local_store.dart';

class AuthSession {
  const AuthSession({required this.token, required this.userId, required this.email, required this.expiresAt});

  final String token;
  final String userId;
  final String email;
  final DateTime expiresAt;

  factory AuthSession.fromJson(Map<String, dynamic> json, {String? token}) {
    final user = (json['user'] as Map).cast<String, dynamic>();
    return AuthSession(
      token: token ?? json['token'] as String,
      userId: user['id'] as String,
      email: user['email'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'userId': userId,
        'email': email,
        'expiresAt': expiresAt.toIso8601String(),
      };

  factory AuthSession.fromStoredJson(Map<String, dynamic> json) => AuthSession(
        token: json['token'] as String,
        userId: json['userId'] as String,
        email: json['email'] as String,
        expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
      );
}

class AuthSessionStore {
  const AuthSessionStore(this.box);

  static const _key = 'auth:session';
  final Box<String> box;

  AuthSession? load() {
    final raw = box.get(_key);
    if (raw == null) return null;
    try {
      final session = AuthSession.fromStoredJson((jsonDecode(raw) as Map).cast<String, dynamic>());
      return session.expiresAt.isAfter(DateTime.now().toUtc()) ? session : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(AuthSession session) => box.put(_key, jsonEncode(session.toJson()));
  Future<void> clear() => box.delete(_key);
}

class AccountApi {
  AccountApi({required this.baseUrl, http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Future<AuthSession> register({required String email, required String password, String? inviteCode}) async {
    final json = await _request('POST', '/v1/auth/register', body: {
      'email': email,
      'password': password,
      if (inviteCode != null && inviteCode.isNotEmpty) 'inviteCode': inviteCode,
    });
    return AuthSession.fromJson(json);
  }

  Future<AuthSession> login({required String email, required String password}) async {
    final json = await _request('POST', '/v1/auth/login', body: {'email': email, 'password': password});
    return AuthSession.fromJson(json);
  }

  Future<AuthSession> validate(AuthSession session) async {
    final json = await _request('GET', '/v1/auth/me', token: session.token);
    return AuthSession.fromJson(json, token: session.token);
  }

  Future<void> logout(String token) async {
    await _request('POST', '/v1/auth/logout', token: token);
  }

  Future<StoredData?> loadSnapshot(String token) async {
    final json = await _request('GET', '/v1/snapshot', token: token);
    if (json['snapshot'] is! Map) return null;
    final snapshot = (json['snapshot'] as Map).cast<String, dynamic>();
    final payload = (snapshot['payload'] as Map).cast<String, dynamic>();
    payload['updatedAt'] ??= snapshot['updatedAt'];
    return StoredData.fromJson(payload);
  }

  Future<void> saveSnapshot(String token, StoredData data) async {
    await _request('PUT', '/v1/snapshot', token: token, body: {
      'payload': data.toJson(),
      'updatedAt': data.updatedAt.toUtc().toIso8601String(),
    });
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    String? token,
    Object? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = {
      'content-type': 'application/json',
      if (token != null) 'authorization': 'Bearer $token',
    };
    final http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers);
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: body == null ? null : jsonEncode(body));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: body == null ? null : jsonEncode(body));
    } else {
      throw StateError('Unsupported HTTP method: $method');
    }
    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(response.body) as Map).cast<String, dynamic>();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AccountApiException(decoded['error']?.toString() ?? 'HTTP ${response.statusCode}');
    }
    return decoded;
  }
}

class AccountApiException implements Exception {
  const AccountApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
