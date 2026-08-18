import 'package:flutter/material.dart';

import 'account_api.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.accounts, required this.onAuthenticated});

  final AccountApi accounts;
  final Future<void> Function(AuthSession session) onAuthenticated;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final inviteCode = TextEditingController();
  bool busy = false;
  String? message;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    inviteCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(Icons.eco, size: 52, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(height: 12),
                        Text('登录 Nutri Agent', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 8),
                        const Text('账号和数据保存在你自己的本地 API 与 SQLite 数据库中。', textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        TextField(
                          controller: email,
                          enabled: !busy,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: '邮箱'),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: password,
                          enabled: !busy,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          decoration: const InputDecoration(labelText: '密码（至少 8 位）'),
                          onSubmitted: (_) => _signIn(),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: inviteCode,
                          enabled: !busy,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: '注册邀请码（仅注册时需要）'),
                        ),
                        if (message != null) ...[
                          const SizedBox(height: 12),
                          Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(onPressed: busy ? null : _signIn, child: const Text('登录')),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: busy ? null : _signUp, child: const Text('创建本地账号')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> _signIn() => _submit(() => widget.accounts.login(
        email: email.text.trim(),
        password: password.text,
      ));

  Future<void> _signUp() => _submit(() => widget.accounts.register(
        email: email.text.trim(),
        password: password.text,
        inviteCode: inviteCode.text.trim(),
      ));

  Future<void> _submit(Future<AuthSession> Function() action) async {
    if (!email.text.contains('@') || password.text.length < 8) {
      setState(() => message = '请输入有效邮箱和至少 8 位密码。');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.onAuthenticated(await action());
    } on AccountApiException catch (error) {
      if (mounted) setState(() => message = error.message);
    } catch (_) {
      if (mounted) setState(() => message = '无法连接本地 API，请确认 npm run dev 正在运行。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
