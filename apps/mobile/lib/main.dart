import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'account_api.dart';
import 'agent_api.dart';
import 'home_shell.dart';
import 'local_store.dart';
import 'login_page.dart';
import 'nutrition_cubit.dart';
import 'remote_store.dart';

const configuredApiUrl = String.fromEnvironment('AGENT_API_URL');

String get apiUrl => configuredApiUrl.isNotEmpty
    ? configuredApiUrl
    : kIsWeb
        ? 'http://localhost:8787'
        : 'http://10.0.2.2:8787';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final box = await Hive.openBox<String>('nutri-agent-local');
  final accounts = AccountApi(baseUrl: apiUrl);
  final sessions = AuthSessionStore(box);
  runApp(NutriAgentApp(box: box, accounts: accounts, sessions: sessions));
}

class NutriAgentApp extends StatelessWidget {
  const NutriAgentApp({super.key, required this.box, required this.accounts, required this.sessions});

  final Box<String> box;
  final AccountApi accounts;
  final AuthSessionStore sessions;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Nutri Agent',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff2e7d5b)),
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        home: SessionRoot(box: box, accounts: accounts, sessions: sessions),
      );
}

class SessionRoot extends StatefulWidget {
  const SessionRoot({super.key, required this.box, required this.accounts, required this.sessions});

  final Box<String> box;
  final AccountApi accounts;
  final AuthSessionStore sessions;

  @override
  State<SessionRoot> createState() => _SessionRootState();
}

class _SessionRootState extends State<SessionRoot> {
  AuthSession? session;
  bool checking = false;

  @override
  void initState() {
    super.initState();
    session = widget.sessions.load();
    checking = session != null;
    if (session != null) unawaited(_validate(session!));
  }

  Future<void> _validate(AuthSession current) async {
    try {
      final validated = await widget.accounts.validate(current);
      await widget.sessions.save(validated);
      if (mounted) setState(() => session = validated);
    } catch (_) {
      await widget.sessions.clear();
      if (mounted) setState(() => session = null);
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  Future<void> _authenticated(AuthSession value) async {
    await widget.sessions.save(value);
    if (mounted) setState(() => session = value);
  }

  Future<void> _signOut() async {
    final current = session;
    if (current != null) {
      try {
        await widget.accounts.logout(current.token);
      } catch (_) {
        // Local session is cleared even if the API is temporarily unavailable.
      }
    }
    await widget.sessions.clear();
    if (mounted) setState(() => session = null);
  }

  @override
  Widget build(BuildContext context) {
    if (checking) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final current = session;
    if (current == null) {
      return LoginPage(accounts: widget.accounts, onAuthenticated: _authenticated);
    }
    return NutritionWorkspace(
      key: ValueKey(current.userId),
      box: widget.box,
      accounts: widget.accounts,
      session: current,
      onSignOut: _signOut,
    );
  }
}

class NutritionWorkspace extends StatefulWidget {
  const NutritionWorkspace({
    super.key,
    required this.box,
    required this.accounts,
    required this.session,
    required this.onSignOut,
  });

  final Box<String> box;
  final AccountApi accounts;
  final AuthSession session;
  final Future<void> Function() onSignOut;

  @override
  State<NutritionWorkspace> createState() => _NutritionWorkspaceState();
}

class _NutritionWorkspaceState extends State<NutritionWorkspace> {
  late final NutritionCubit cubit;

  @override
  void initState() {
    super.initState();
    final local = LocalStore(widget.box, ownerId: widget.session.userId);
    final remote = RemoteStore(accounts: widget.accounts, accessToken: () => widget.session.token);
    cubit = NutritionCubit(
      api: AgentApi(baseUrl: apiUrl, accessToken: () => widget.session.token),
      store: local,
      remote: remote,
      initial: local.load(),
    );
    unawaited(cubit.initialize());
  }

  @override
  void dispose() {
    cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
        value: cubit,
        child: HomeShell(
          serverSyncEnabled: true,
          accountEmail: widget.session.email,
          onSignOut: widget.onSignOut,
        ),
      );
}
