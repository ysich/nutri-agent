import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'agent_api.dart';
import 'home_shell.dart';
import 'local_store.dart';
import 'nutrition_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final box = await Hive.openBox<String>('nutri-agent-local');
  final store = LocalStore(box);
  const apiUrl = String.fromEnvironment('AGENT_API_URL', defaultValue: 'http://10.0.2.2:8787');
  final cubit = NutritionCubit(api: AgentApi(baseUrl: apiUrl), store: store, initial: store.load());
  await cubit.seedDefaultsIfEmpty();
  runApp(BlocProvider.value(value: cubit, child: const NutriAgentApp()));
}

class NutriAgentApp extends StatelessWidget {
  const NutriAgentApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Nutri Agent',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff2e7d5b)),
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        home: const HomeShell(),
      );
}

