import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? message;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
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
                        const Text('登录后，食材、计划、记录和记忆会绑定到你的账号。', textAlign: TextAlign.center),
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
                          decoration: const InputDecoration(labelText: '密码（至少 6 位）'),
                          onSubmitted: (_) => _signIn(),
                        ),
                        if (message != null) ...[
                          const SizedBox(height: 12),
                          Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: busy ? null : _signIn,
                          child: const Text('登录'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: busy ? null : _signUp,
                          child: const Text('创建免费账号'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> _signIn() => _submit(() async {
        await widget.client.auth.signInWithPassword(email: email.text.trim(), password: password.text);
      });

  Future<void> _signUp() => _submit(() async {
        final result = await widget.client.auth.signUp(email: email.text.trim(), password: password.text);
        if (result.session == null && mounted) {
          setState(() => message = '注册成功，请先打开确认邮件完成验证。');
        }
      });

  Future<void> _submit(Future<void> Function() action) async {
    if (!email.text.contains('@') || password.text.length < 6) {
      setState(() => message = '请输入有效邮箱和至少 6 位密码。');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } on AuthException catch (error) {
      if (mounted) setState(() => message = '认证失败：${error.message}');
    } catch (_) {
      if (mounted) setState(() => message = '暂时无法连接登录服务，请稍后重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
