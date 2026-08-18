import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'agent_api.dart';
import 'cloud_store.dart';
import 'home_shell.dart';
import 'local_store.dart';
import 'login_page.dart';
import 'nutrition_cubit.dart';

const apiUrl = String.fromEnvironment('AGENT_API_URL', defaultValue: 'http://10.0.2.2:8787');
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final box = await Hive.openBox<String>('nutri-agent-local');

  SupabaseClient? supabase;
  String? configurationError;
  final supabaseKey = supabasePublishableKey.isNotEmpty ? supabasePublishableKey : supabaseAnonKey;
  if (supabaseUrl.isNotEmpty || supabaseKey.isNotEmpty) {
    if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
      configurationError = 'SUPABASE_URL 和 SUPABASE_PUBLISHABLE_KEY 必须同时配置。';
    } else {
      await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
      supabase = Supabase.instance.client;
    }
  }

  runApp(NutriAgentApp(box: box, supabase: supabase, configurationError: configurationError));
}

class NutriAgentApp extends StatelessWidget {
  const NutriAgentApp({super.key, required this.box, this.supabase, this.configurationError});

  final Box<String> box;
  final SupabaseClient? supabase;
  final String? configurationError;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Nutri Agent',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff2e7d5b)),
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        home: configurationError == null
            ? SessionRoot(box: box, supabase: supabase)
            : Scaffold(body: Center(child: Text(configurationError!))),
      );
}

class SessionRoot extends StatefulWidget {
  const SessionRoot({super.key, required this.box, this.supabase});

  final Box<String> box;
  final SupabaseClient? supabase;

  @override
  State<SessionRoot> createState() => _SessionRootState();
}

class _SessionRootState extends State<SessionRoot> {
  StreamSubscription<AuthState>? subscription;
  Session? session;

  @override
  void initState() {
    super.initState();
    session = widget.supabase?.auth.currentSession;
    subscription = widget.supabase?.auth.onAuthStateChange.listen((event) {
      if (mounted) setState(() => session = event.session);
    });
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.supabase;
    if (client != null && session == null) return LoginPage(client: client);
    final user = session?.user;
    return NutritionWorkspace(
      key: ValueKey(user?.id ?? 'guest'),
      box: widget.box,
      supabase: client,
      session: session,
    );
  }
}

class NutritionWorkspace extends StatefulWidget {
  const NutritionWorkspace({super.key, required this.box, this.supabase, this.session});

  final Box<String> box;
  final SupabaseClient? supabase;
  final Session? session;

  @override
  State<NutritionWorkspace> createState() => _NutritionWorkspaceState();
}

class _NutritionWorkspaceState extends State<NutritionWorkspace> {
  late final NutritionCubit cubit;

  @override
  void initState() {
    super.initState();
    final user = widget.session?.user;
    final ownerId = user?.id ?? 'guest';
    final local = LocalStore(widget.box, ownerId: ownerId);
    final cloud = user == null || widget.supabase == null
        ? null
        : CloudStore(client: widget.supabase!, userId: user.id);
    cubit = NutritionCubit(
      api: AgentApi(
        baseUrl: apiUrl,
        accessToken: () => widget.supabase?.auth.currentSession?.accessToken,
      ),
      store: local,
      cloud: cloud,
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
          cloudEnabled: widget.session != null,
          accountEmail: widget.session?.user.email,
          onSignOut: widget.session == null ? null : widget.supabase!.auth.signOut,
        ),
      );
}
