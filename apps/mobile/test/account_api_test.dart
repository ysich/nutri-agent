import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nutri_agent_mobile/account_api.dart';

void main() {
  test('注册会发送邀请码并保存本地会话字段', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/v1/auth/register');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['email'], 'owner@example.com');
      expect(body['inviteCode'], 'private-code');
      return http.Response(
        jsonEncode({
          'token': 'local-token',
          'expiresAt': '2026-09-18T12:00:00.000Z',
          'user': {'id': 'user-1', 'email': 'owner@example.com'},
        }),
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    final api = AccountApi(baseUrl: 'http://localhost:8787', client: client);

    final session = await api.register(
      email: 'owner@example.com',
      password: 'local-password',
      inviteCode: 'private-code',
    );

    expect(session.token, 'local-token');
    expect(session.userId, 'user-1');
    expect(session.email, 'owner@example.com');
  });
}
