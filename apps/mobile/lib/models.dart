typedef Json = Map<String, dynamic>;

enum MealSlot { breakfast, lunch, dinner, snack }

extension MealSlotLabel on MealSlot {
  String get label => switch (this) {
        MealSlot.breakfast => '早餐',
        MealSlot.lunch => '午餐',
        MealSlot.dinner => '晚餐',
        MealSlot.snack => '加餐',
      };
}

class Nutrients {
  const Nutrients({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
  });

  const Nutrients.zero() : this(kcal: 0, proteinG: 0, carbsG: 0, fatG: 0, fiberG: 0);

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;

  factory Nutrients.fromJson(Json json) => Nutrients(
        kcal: _number(json['kcal']),
        proteinG: _number(json['proteinG']),
        carbsG: _number(json['carbsG']),
        fatG: _number(json['fatG']),
        fiberG: _number(json['fiberG']),
      );

  Json toJson() => {
        'kcal': kcal,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
        'fiberG': fiberG,
      };
}

enum NutritionGoal { lose, maintain, gain }

extension NutritionGoalLabel on NutritionGoal {
  String get label => switch (this) {
        NutritionGoal.lose => '减脂',
        NutritionGoal.maintain => '保持',
        NutritionGoal.gain => '增重',
      };
}

class UserProfile {
  const UserProfile({
    required this.targetKcal,
    required this.goal,
    required this.allergies,
    required this.dislikes,
    this.diet,
  });

  const UserProfile.defaults()
      : this(
          targetKcal: 1800,
          goal: NutritionGoal.maintain,
          allergies: const [],
          dislikes: const [],
        );

  final double targetKcal;
  final NutritionGoal goal;
  final List<String> allergies;
  final List<String> dislikes;
  final String? diet;

  factory UserProfile.fromJson(Json json) => UserProfile(
        targetKcal: _number(json['targetKcal']),
        goal: NutritionGoal.values.where((value) => value.name == json['goal']).firstOrNull ?? NutritionGoal.maintain,
        allergies: (json['allergies'] as List? ?? const []).cast<String>(),
        dislikes: (json['dislikes'] as List? ?? const []).cast<String>(),
        diet: json['diet'] as String?,
      );

  Json toJson() => {
        'targetKcal': targetKcal,
        'goal': goal.name,
        'allergies': allergies,
        'dislikes': dislikes,
        if (diet != null && diet!.isNotEmpty) 'diet': diet,
      };
}

class PantryItem {
  const PantryItem({
    required this.id,
    required this.name,
    required this.amount,
    required this.unit,
    required this.nutritionPer100g,
    this.gramsAvailable,
  });

  final String id;
  final String name;
  final double amount;
  final String unit;
  final double? gramsAvailable;
  final Nutrients nutritionPer100g;

  factory PantryItem.fromJson(Json json) => PantryItem(
        id: json['id'] as String,
        name: json['name'] as String,
        amount: _number(json['amount']),
        unit: json['unit'] as String,
        gramsAvailable: json['gramsAvailable'] == null ? null : _number(json['gramsAvailable']),
        nutritionPer100g: Nutrients.fromJson((json['nutritionPer100g'] as Map).cast<String, dynamic>()),
      );

  Json toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'unit': unit,
        if (gramsAvailable != null) 'gramsAvailable': gramsAvailable,
        'nutritionPer100g': nutritionPer100g.toJson(),
      };
}

class PlannedFood {
  const PlannedFood({
    required this.id,
    required this.foodId,
    required this.name,
    required this.amountGrams,
    required this.nutrients,
    this.pantryItemId,
  });

  final String id;
  final String foodId;
  final String name;
  final double amountGrams;
  final Nutrients nutrients;
  final String? pantryItemId;

  factory PlannedFood.fromJson(Json json) => PlannedFood(
        id: json['id'] as String,
        foodId: json['foodId'] as String,
        name: json['name'] as String,
        amountGrams: _number(json['amountGrams']),
        nutrients: Nutrients.fromJson((json['nutrients'] as Map).cast<String, dynamic>()),
        pantryItemId: json['pantryItemId'] as String?,
      );

  Json toJson() => {
        'id': id,
        'foodId': foodId,
        'name': name,
        'amountGrams': amountGrams,
        'nutrients': nutrients.toJson(),
        if (pantryItemId != null) 'pantryItemId': pantryItemId,
      };
}

class PlannedMeal {
  const PlannedMeal({
    required this.id,
    required this.slot,
    required this.title,
    required this.items,
    required this.nutrients,
  });

  final String id;
  final MealSlot slot;
  final String title;
  final List<PlannedFood> items;
  final Nutrients nutrients;

  factory PlannedMeal.fromJson(Json json) => PlannedMeal(
        id: json['id'] as String,
        slot: MealSlot.values.byName(json['slot'] as String),
        title: json['title'] as String,
        items: (json['items'] as List)
            .map((item) => PlannedFood.fromJson((item as Map).cast<String, dynamic>()))
            .toList(),
        nutrients: Nutrients.fromJson((json['nutrients'] as Map).cast<String, dynamic>()),
      );

  Json toJson() => {
        'id': id,
        'slot': slot.name,
        'title': title,
        'items': items.map((item) => item.toJson()).toList(),
        'nutrients': nutrients.toJson(),
      };
}

class DailyPlan {
  const DailyPlan({
    required this.id,
    required this.date,
    required this.targetKcal,
    required this.meals,
    required this.nutrients,
    required this.rationale,
    required this.warnings,
  });

  final String id;
  final String date;
  final double targetKcal;
  final List<PlannedMeal> meals;
  final Nutrients nutrients;
  final String rationale;
  final List<String> warnings;

  factory DailyPlan.fromJson(Json json) => DailyPlan(
        id: json['id'] as String,
        date: json['date'] as String,
        targetKcal: _number(json['targetKcal']),
        meals: (json['meals'] as List)
            .map((meal) => PlannedMeal.fromJson((meal as Map).cast<String, dynamic>()))
            .toList(),
        nutrients: Nutrients.fromJson((json['nutrients'] as Map).cast<String, dynamic>()),
        rationale: json['rationale'] as String,
        warnings: (json['warnings'] as List? ?? const []).cast<String>(),
      );

  Json toJson() => {
        'id': id,
        'date': date,
        'targetKcal': targetKcal,
        'meals': meals.map((meal) => meal.toJson()).toList(),
        'nutrients': nutrients.toJson(),
        'rationale': rationale,
        'warnings': warnings,
      };
}

class ActualIntake {
  const ActualIntake({
    required this.id,
    required this.slot,
    required this.name,
    required this.nutrients,
    required this.recordedAt,
    this.foodId,
    this.plannedItemId,
  });

  final String id;
  final MealSlot slot;
  final String name;
  final String? foodId;
  final String? plannedItemId;
  final Nutrients nutrients;
  final String recordedAt;

  factory ActualIntake.fromJson(Json json) => ActualIntake(
        id: json['id'] as String,
        slot: MealSlot.values.byName(json['slot'] as String),
        name: json['name'] as String,
        foodId: json['foodId'] as String?,
        plannedItemId: json['plannedItemId'] as String?,
        nutrients: Nutrients.fromJson((json['nutrients'] as Map).cast<String, dynamic>()),
        recordedAt: json['recordedAt'] as String,
      );

  Json toJson() => {
        'id': id,
        'slot': slot.name,
        'name': name,
        if (foodId != null) 'foodId': foodId,
        if (plannedItemId != null) 'plannedItemId': plannedItemId,
        'nutrients': nutrients.toJson(),
        'recordedAt': recordedAt,
      };
}

class DailyReview {
  const DailyReview({
    required this.adherenceRate,
    required this.planned,
    required this.actual,
    required this.delta,
    required this.completed,
    required this.missed,
    required this.extras,
    required this.summary,
    required this.wins,
    required this.adjustments,
  });

  final int adherenceRate;
  final Nutrients planned;
  final Nutrients actual;
  final Nutrients delta;
  final List<PlannedFood> completed;
  final List<PlannedFood> missed;
  final List<ActualIntake> extras;
  final String summary;
  final List<String> wins;
  final List<String> adjustments;

  factory DailyReview.fromJson(Json json) => DailyReview(
        adherenceRate: (json['adherenceRate'] as num).round(),
        planned: Nutrients.fromJson((json['planned'] as Map).cast<String, dynamic>()),
        actual: Nutrients.fromJson((json['actual'] as Map).cast<String, dynamic>()),
        delta: Nutrients.fromJson((json['delta'] as Map).cast<String, dynamic>()),
        completed: (json['completed'] as List)
            .map((item) => PlannedFood.fromJson((item as Map).cast<String, dynamic>()))
            .toList(),
        missed: (json['missed'] as List)
            .map((item) => PlannedFood.fromJson((item as Map).cast<String, dynamic>()))
            .toList(),
        extras: (json['extras'] as List)
            .map((item) => ActualIntake.fromJson((item as Map).cast<String, dynamic>()))
            .toList(),
        summary: json['summary'] as String,
        wins: (json['wins'] as List).cast<String>(),
        adjustments: (json['adjustments'] as List).cast<String>(),
      );
}

class ChatMessage {
  const ChatMessage({required this.role, required this.content});
  final String role;
  final String content;

  Json toJson() => {'role': role, 'content': content};
  factory ChatMessage.fromJson(Json json) => ChatMessage(role: json['role'] as String, content: json['content'] as String);
}

class UserMemory {
  const UserMemory({required this.preferences, required this.avoidances, required this.notes});
  const UserMemory.empty() : this(preferences: const [], avoidances: const [], notes: const []);

  final List<String> preferences;
  final List<String> avoidances;
  final List<String> notes;

  Json toJson() => {'preferences': preferences, 'avoidances': avoidances, 'notes': notes};
  factory UserMemory.fromJson(Json json) => UserMemory(
        preferences: (json['preferences'] as List? ?? const []).cast<String>(),
        avoidances: (json['avoidances'] as List? ?? const []).cast<String>(),
        notes: (json['notes'] as List? ?? const []).cast<String>(),
      );
}

class MemoryProposal {
  const MemoryProposal({required this.kind, required this.value, required this.reason});
  final String kind;
  final String value;
  final String reason;

  factory MemoryProposal.fromJson(Json json) => MemoryProposal(
        kind: json['kind'] as String,
        value: json['value'] as String,
        reason: json['reason'] as String,
      );
}

double _number(dynamic value) => (value as num?)?.toDouble() ?? 0;
