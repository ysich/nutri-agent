import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'models.dart';
import 'nutrition_cubit.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.serverSyncEnabled,
    this.accountEmail,
    this.onSignOut,
  });

  final bool serverSyncEnabled;
  final String? accountEmail;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) => BlocBuilder<NutritionCubit, NutritionState>(
        builder: (context, state) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card.outlined(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.account_circle_outlined),
                    title: Text(accountEmail ?? '本地访客模式'),
                    subtitle: Text(serverSyncEnabled ? '数据已绑定到本地服务器账号' : '仅保存在当前设备'),
                  ),
                  if (serverSyncEnabled) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: state.syncing
                          ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.cloud_done_outlined),
                      title: Text(state.syncing ? '正在同步' : '本地服务器同步'),
                      subtitle: Text(state.lastSyncedAt == null ? '等待首次同步' : '上次同步：${_time(state.lastSyncedAt!)}'),
                      trailing: IconButton(
                        tooltip: '立即同步',
                        onPressed: state.syncing ? null : context.read<NutritionCubit>().syncNow,
                        icon: const Icon(Icons.sync),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card.outlined(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.tune),
                    title: const Text('饮食目标'),
                    subtitle: Text('${state.profile.targetKcal.round()} kcal · ${state.profile.goal.label}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _editProfile(context, state.profile),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    title: const Text('过敏'),
                    subtitle: Text(state.profile.allergies.isEmpty ? '未设置' : state.profile.allergies.join('、')),
                  ),
                  ListTile(
                    title: const Text('不喜欢的食物'),
                    subtitle: Text(state.profile.dislikes.isEmpty ? '未设置' : state.profile.dislikes.join('、')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Card.outlined(
              child: ListTile(
                leading: Icon(Icons.security_outlined),
                title: Text('AI 配置由服务端管理'),
                subtitle: Text('模型密钥不会保存或下发到客户端，普通用户无法查看管理员密钥。'),
              ),
            ),
            if (onSignOut != null) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('退出登录'),
              ),
            ],
          ],
        ),
      );

  Future<void> _editProfile(BuildContext context, UserProfile profile) async {
    final calories = TextEditingController(text: profile.targetKcal.round().toString());
    final allergies = TextEditingController(text: profile.allergies.join('，'));
    final dislikes = TextEditingController(text: profile.dislikes.join('，'));
    final diet = TextEditingController(text: profile.diet ?? '');
    var goal = profile.goal;
    final result = await showDialog<UserProfile>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('编辑饮食设置'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: calories,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '每日目标热量 kcal'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<NutritionGoal>(
                  initialValue: goal,
                  decoration: const InputDecoration(labelText: '目标'),
                  items: NutritionGoal.values.map((item) => DropdownMenuItem(value: item, child: Text(item.label))).toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => goal = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(controller: allergies, decoration: const InputDecoration(labelText: '过敏（逗号分隔）')),
                const SizedBox(height: 12),
                TextField(controller: dislikes, decoration: const InputDecoration(labelText: '不喜欢（逗号分隔）')),
                const SizedBox(height: 12),
                TextField(controller: diet, decoration: const InputDecoration(labelText: '饮食方式（可选）')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                final target = double.tryParse(calories.text);
                if (target == null || target < 800 || target > 6000) return;
                Navigator.pop(
                  dialogContext,
                  UserProfile(
                    targetKcal: target,
                    goal: goal,
                    allergies: _items(allergies.text),
                    dislikes: _items(dislikes.text),
                    diet: diet.text.trim().isEmpty ? null : diet.text.trim(),
                  ),
                );
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    calories.dispose();
    allergies.dispose();
    dislikes.dispose();
    diet.dispose();
    if (result != null && context.mounted) await context.read<NutritionCubit>().updateProfile(result);
  }

  static List<String> _items(String value) => value
      .split(RegExp(r'[,，、]'))
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toSet()
      .toList();

  static String _time(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.month}-${local.day} ${two(local.hour)}:${two(local.minute)}';
  }
}
