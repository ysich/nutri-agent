import 'package:flutter_test/flutter_test.dart';
import 'package:nutri_agent_mobile/local_store.dart';
import 'package:nutri_agent_mobile/models.dart';

void main() {
  test('用户快照可完整序列化并恢复', () {
    final updatedAt = DateTime.utc(2026, 8, 18, 12, 30);
    final snapshot = StoredData(
      profile: const UserProfile(
        targetKcal: 1650,
        goal: NutritionGoal.lose,
        allergies: ['花生'],
        dislikes: ['香菜'],
        diet: '高蛋白',
      ),
      pantry: const [
        PantryItem(
          id: 'egg',
          name: '鸡蛋',
          amount: 2,
          unit: '个',
          nutritionPer100g: Nutrients(kcal: 143, proteinG: 12.6, carbsG: 0.7, fatG: 9.5, fiberG: 0),
        ),
      ],
      actual: const [],
      chat: const [ChatMessage(role: 'user', content: '记住我不吃花生')],
      memory: const UserMemory(preferences: ['高蛋白'], avoidances: ['花生'], notes: []),
      updatedAt: updatedAt,
    );

    final restored = StoredData.fromJson(snapshot.toJson());

    expect(restored.profile.targetKcal, 1650);
    expect(restored.profile.goal, NutritionGoal.lose);
    expect(restored.profile.allergies, ['花生']);
    expect(restored.pantry.single.name, '鸡蛋');
    expect(restored.chat.single.content, '记住我不吃花生');
    expect(restored.memory.avoidances, ['花生']);
    expect(restored.updatedAt, updatedAt);
  });
}
