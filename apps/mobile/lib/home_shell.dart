import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'models.dart';
import 'nutrition_cubit.dart';
import 'settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.serverSyncEnabled,
    this.accountEmail,
    this.onSignOut,
  });

  final bool serverSyncEnabled;
  final String? accountEmail;
  final Future<void> Function()? onSignOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  static const titles = ['今天', '家中食材', '晚间复盘', '饮食助手', '设置'];

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: Text(titles[index])),
          body: Column(
            children: [
              if (state.busy) const LinearProgressIndicator(),
              if (state.error != null)
                MaterialBanner(
                  content: Text(state.error!),
                  actions: [TextButton(onPressed: () {}, child: const Text('知道了'))],
                ),
              Expanded(
                child: IndexedStack(
                  index: index,
                  children: [
                    const TodayPage(),
                    const PantryPage(),
                    const ReviewPage(),
                    const ChatPage(),
                    SettingsPage(
                      serverSyncEnabled: widget.serverSyncEnabled,
                      accountEmail: widget.accountEmail,
                      onSignOut: widget.onSignOut,
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (value) => setState(() => index = value),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: '今天'),
              NavigationDestination(icon: Icon(Icons.kitchen_outlined), selectedIcon: Icon(Icons.kitchen), label: '食材'),
              NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: '复盘'),
              NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: '助手'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '设置'),
            ],
          ),
        ),
      );
}

class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) {
          final plan = state.plan;
          if (plan == null) {
            return _EmptyState(
              icon: Icons.restaurant_menu,
              title: '从家中食材开始规划',
              subtitle: 'Agent 会生成草案，热量由程序重新计算。',
              action: FilledButton.icon(
                onPressed: state.busy ? null : context.read<NutritionCubit>().generatePlan,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('生成今天的计划'),
              ),
            );
          }
          final completedIds = state.actual.map((item) => item.plannedItemId).toSet();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _NutritionSummary(title: '${plan.nutrients.kcal.round()} / ${plan.targetKcal.round()} kcal', nutrients: plan.nutrients),
              const SizedBox(height: 12),
              Text(plan.rationale, style: Theme.of(context).textTheme.bodyMedium),
              for (final warning in plan.warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('• $warning', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 12),
              for (final meal in plan.meals)
                Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(meal.title, style: Theme.of(context).textTheme.titleMedium)),
                            Text('${meal.nutrients.kcal.round()} kcal'),
                          ],
                        ),
                        const Divider(),
                        for (final food in meal.items)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(food.name),
                            subtitle: Text('${food.amountGrams.round()} g · ${food.nutrients.kcal.round()} kcal'),
                            trailing: completedIds.contains(food.id)
                                ? const Icon(Icons.check_circle, color: Colors.green)
                                : TextButton(
                                    onPressed: () => context.read<NutritionCubit>().recordPlanned(meal.slot, food),
                                    child: const Text('按计划吃了'),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _showExtraDialog(context),
                icon: const Icon(Icons.add),
                label: const Text('记录计划外食物'),
              ),
              TextButton.icon(
                onPressed: state.busy ? null : context.read<NutritionCubit>().generatePlan,
                icon: const Icon(Icons.refresh),
                label: const Text('重新生成计划'),
              ),
            ],
          );
        },
      );

  Future<void> _showExtraDialog(BuildContext context) async {
    final name = TextEditingController();
    final kcal = TextEditingController();
    final result = await showDialog<(String, double)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('记录计划外食物'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: '食物名称')),
            const SizedBox(height: 12),
            TextField(controller: kcal, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '热量 kcal')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(kcal.text);
              if (name.text.trim().isNotEmpty && value != null) Navigator.pop(dialogContext, (name.text.trim(), value));
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    name.dispose();
    kcal.dispose();
    if (result != null && context.mounted) {
      await context.read<NutritionCubit>().recordExtra(name: result.$1, kcal: result.$2);
    }
  }
}

class PantryPage extends StatelessWidget {
  const PantryPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.tonalIcon(
              onPressed: () => _showAddDialog(context),
              icon: const Icon(Icons.add),
              label: const Text('添加食材'),
            ),
            const SizedBox(height: 12),
            for (final item in state.pantry)
              Card.outlined(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.eco_outlined)),
                  title: Text(item.name),
                  subtitle: Text('${item.amount.round()} ${item.unit} · ${item.nutritionPer100g.kcal.round()} kcal/100g'),
                ),
              ),
          ],
        ),
      );

  Future<void> _showAddDialog(BuildContext context) async {
    final name = TextEditingController();
    final grams = TextEditingController();
    final kcal = TextEditingController();
    final result = await showDialog<(String, double, double)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('添加家中食材'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: '名称')),
            const SizedBox(height: 12),
            TextField(controller: grams, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '现有克数')),
            const SizedBox(height: 12),
            TextField(controller: kcal, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '每100克热量')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              final gramValue = double.tryParse(grams.text);
              final kcalValue = double.tryParse(kcal.text);
              if (name.text.trim().isNotEmpty && gramValue != null && kcalValue != null) {
                Navigator.pop(dialogContext, (name.text.trim(), gramValue, kcalValue));
              }
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
    name.dispose();
    grams.dispose();
    kcal.dispose();
    if (result != null && context.mounted) {
      await context.read<NutritionCubit>().addPantryItem(name: result.$1, grams: result.$2, kcalPer100g: result.$3);
    }
  }
}

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) {
          final review = state.review;
          if (review == null) {
            return _EmptyState(
              icon: Icons.fact_check_outlined,
              title: '结束一天时进行复盘',
              subtitle: '程序先计算计划内、未完成和计划外项目，再由 Agent 解释。',
              action: FilledButton(
                onPressed: state.busy ? null : context.read<NutritionCubit>().generateReview,
                child: const Text('生成晚间复盘'),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _NutritionSummary(title: '计划完成率 ${review.adherenceRate}%', nutrients: review.actual),
              const SizedBox(height: 16),
              Text(review.summary, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              _BulletSection(title: '做得不错', values: review.wins),
              _BulletSection(title: '明天可以调整', values: review.adjustments),
              _BulletSection(title: '计划内完成', values: review.completed.map((item) => item.name).toList()),
              _BulletSection(title: '计划外', values: review.extras.map((item) => item.name).toList()),
              FilledButton.tonal(
                onPressed: state.busy ? null : context.read<NutritionCubit>().generateReview,
                child: const Text('重新复盘'),
              ),
            ],
          );
        },
      );
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) => Column(
          children: [
            Expanded(
              child: state.chat.isEmpty
                  ? const _EmptyState(
                      icon: Icons.auto_awesome,
                      title: '问问你的饮食助手',
                      subtitle: '例如：“根据家里的食材，午餐还能怎么换？”',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: state.chat.length,
                      itemBuilder: (context, index) {
                        final message = state.chat[index];
                        final mine = message.role == 'user';
                        return Align(
                          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Card(
                            color: mine ? Theme.of(context).colorScheme.primaryContainer : null,
                            child: Padding(padding: const EdgeInsets.all(12), child: Text(message.content)),
                          ),
                        );
                      },
                    ),
            ),
            if (state.memoryProposals.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('要记住这件事吗？', style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(state.memoryProposals.first.value),
                        Text(state.memoryProposals.first.reason, style: Theme.of(context).textTheme.bodySmall),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => context.read<NutritionCubit>().rejectMemory(state.memoryProposals.first),
                              child: const Text('忽略'),
                            ),
                            FilledButton.tonal(
                              onPressed: () => context.read<NutritionCubit>().acceptMemory(state.memoryProposals.first),
                              child: const Text('记住'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        decoration: const InputDecoration(hintText: '告诉我你吃了什么，或者问一个问题'),
                        onSubmitted: (_) => _send(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: state.busy ? null : () => _send(context),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  void _send(BuildContext context) {
    final value = controller.text.trim();
    if (value.isEmpty) return;
    controller.clear();
    context.read<NutritionCubit>().sendChat(value);
  }
}

class _NutritionSummary extends StatelessWidget {
  const _NutritionSummary({required this.title, required this.nutrients});
  final String title;
  final Nutrients nutrients;

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('蛋白质 ${nutrients.proteinG.round()}g   碳水 ${nutrients.carbsG.round()}g   脂肪 ${nutrients.fatG.round()}g'),
            ],
          ),
        ),
      );
}

class _BulletSection extends StatelessWidget {
  const _BulletSection({required this.title, required this.values});
  final String title;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final value in values) Text('• $value'),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.subtitle, this.action});
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(subtitle, textAlign: TextAlign.center),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      );
}
