import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import 'agent_api.dart';
import 'local_store.dart';
import 'models.dart';

class NutritionState {
  const NutritionState({
    required this.pantry,
    required this.actual,
    required this.chat,
    required this.memory,
    this.memoryProposals = const [],
    this.plan,
    this.review,
    this.busy = false,
    this.error,
  });

  final List<PantryItem> pantry;
  final DailyPlan? plan;
  final List<ActualIntake> actual;
  final DailyReview? review;
  final List<ChatMessage> chat;
  final UserMemory memory;
  final List<MemoryProposal> memoryProposals;
  final bool busy;
  final String? error;

  NutritionState copyWith({
    List<PantryItem>? pantry,
    DailyPlan? plan,
    List<ActualIntake>? actual,
    DailyReview? review,
    List<ChatMessage>? chat,
    UserMemory? memory,
    List<MemoryProposal>? memoryProposals,
    bool? busy,
    String? error,
    bool clearError = false,
  }) =>
      NutritionState(
        pantry: pantry ?? this.pantry,
        plan: plan ?? this.plan,
        actual: actual ?? this.actual,
        review: review ?? this.review,
        chat: chat ?? this.chat,
        memory: memory ?? this.memory,
        memoryProposals: memoryProposals ?? this.memoryProposals,
        busy: busy ?? this.busy,
        error: clearError ? null : error ?? this.error,
      );
}

class NutritionCubit extends Cubit<NutritionState> {
  NutritionCubit({required AgentApi api, required LocalStore store, required StoredData initial})
      : _api = api,
        _store = store,
        super(NutritionState(
          pantry: initial.pantry,
          plan: initial.plan,
          actual: initial.actual,
          chat: initial.chat,
          memory: initial.memory,
        ));

  final AgentApi _api;
  final LocalStore _store;
  static const _uuid = Uuid();

  Future<void> seedDefaultsIfEmpty() async {
    if (state.pantry.isNotEmpty) return;
    const seed = [
      PantryItem(
        id: 'eggs',
        name: '鸡蛋',
        amount: 8,
        unit: '个',
        gramsAvailable: 400,
        nutritionPer100g: Nutrients(kcal: 143, proteinG: 12.6, carbsG: 0.7, fatG: 9.5, fiberG: 0),
      ),
      PantryItem(
        id: 'rice',
        name: '熟米饭',
        amount: 600,
        unit: 'g',
        nutritionPer100g: Nutrients(kcal: 130, proteinG: 2.4, carbsG: 28.2, fatG: 0.3, fiberG: 0.4),
      ),
      PantryItem(
        id: 'broccoli',
        name: '西兰花',
        amount: 500,
        unit: 'g',
        nutritionPer100g: Nutrients(kcal: 35, proteinG: 2.4, carbsG: 7.2, fatG: 0.4, fiberG: 3.3),
      ),
    ];
    emit(state.copyWith(pantry: seed));
    await _store.savePantry(seed);
  }

  Future<void> addPantryItem({required String name, required double grams, required double kcalPer100g}) async {
    final next = [
      ...state.pantry,
      PantryItem(
        id: _uuid.v4(),
        name: name,
        amount: grams,
        unit: 'g',
        gramsAvailable: grams,
        nutritionPer100g: Nutrients(kcal: kcalPer100g, proteinG: 0, carbsG: 0, fatG: 0, fiberG: 0),
      ),
    ];
    emit(state.copyWith(pantry: next, clearError: true));
    await _store.savePantry(next);
  }

  Future<void> generatePlan() async => _guard(() async {
        final plan = await _api.createPlan(state.pantry);
        emit(state.copyWith(plan: plan, clearError: true));
        await _store.savePlan(plan);
      });

  Future<void> recordPlanned(MealSlot slot, PlannedFood food) async {
    if (state.actual.any((item) => item.plannedItemId == food.id)) return;
    final next = [
      ...state.actual,
      ActualIntake(
        id: _uuid.v4(),
        slot: slot,
        name: food.name,
        foodId: food.foodId,
        plannedItemId: food.id,
        nutrients: food.nutrients,
        recordedAt: DateTime.now().toIso8601String(),
      ),
    ];
    emit(state.copyWith(actual: next, clearError: true));
    await _store.saveActual(next);
  }

  Future<void> recordExtra({required String name, required double kcal}) async {
    final next = [
      ...state.actual,
      ActualIntake(
        id: _uuid.v4(),
        slot: MealSlot.snack,
        name: name,
        nutrients: Nutrients(kcal: kcal, proteinG: 0, carbsG: 0, fatG: 0, fiberG: 0),
        recordedAt: DateTime.now().toIso8601String(),
      ),
    ];
    emit(state.copyWith(actual: next, clearError: true));
    await _store.saveActual(next);
  }

  Future<void> generateReview() async {
    final plan = state.plan;
    if (plan == null) {
      emit(state.copyWith(error: '请先生成今天的计划。'));
      return;
    }
    await _guard(() async {
      final review = await _api.review(plan, state.actual);
      emit(state.copyWith(review: review, clearError: true));
    });
  }

  Future<void> sendChat(String message) async {
    final userMessage = ChatMessage(role: 'user', content: message);
    final pending = [...state.chat, userMessage];
    emit(state.copyWith(chat: pending, busy: true, clearError: true));
    await _store.saveChat(pending);
    try {
      final answer = await _api.chat(
        message: message,
        history: pending,
        pantry: state.pantry,
        plan: state.plan,
        actual: state.actual,
        memory: state.memory,
      );
      final completed = [...pending, ChatMessage(role: 'assistant', content: answer.message)];
      emit(state.copyWith(
        chat: completed,
        memoryProposals: [...state.memoryProposals, ...answer.memoryProposals],
        busy: false,
        clearError: true,
      ));
      await _store.saveChat(completed);
    } catch (error) {
      emit(state.copyWith(busy: false, error: error.toString()));
    }
  }

  Future<void> acceptMemory(MemoryProposal proposal) async {
    final preferences = [...state.memory.preferences];
    final avoidances = [...state.memory.avoidances];
    final notes = [...state.memory.notes];
    switch (proposal.kind) {
      case 'preference':
        _addUnique(preferences, proposal.value);
        break;
      case 'avoidance':
      case 'allergy':
        _addUnique(avoidances, proposal.value);
        break;
      case 'goal':
      case 'note':
        _addUnique(notes, proposal.value);
        break;
    }
    final memory = UserMemory(preferences: preferences, avoidances: avoidances, notes: notes);
    emit(state.copyWith(memory: memory, memoryProposals: _withoutProposal(proposal), clearError: true));
    await _store.saveMemory(memory);
  }

  void rejectMemory(MemoryProposal proposal) {
    emit(state.copyWith(memoryProposals: _withoutProposal(proposal), clearError: true));
  }

  List<MemoryProposal> _withoutProposal(MemoryProposal proposal) => state.memoryProposals
      .where((item) => item.kind != proposal.kind || item.value != proposal.value)
      .toList();

  static void _addUnique(List<String> target, String value) {
    if (!target.any((item) => item.toLowerCase() == value.toLowerCase())) target.add(value);
  }

  Future<void> _guard(Future<void> Function() action) async {
    emit(state.copyWith(busy: true, clearError: true));
    try {
      await action();
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, error: error.toString()));
    }
  }
}
