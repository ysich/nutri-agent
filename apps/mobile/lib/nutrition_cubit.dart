import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import 'agent_api.dart';
import 'local_store.dart';
import 'models.dart';
import 'remote_store.dart';

class NutritionState {
  const NutritionState({
    required this.profile,
    required this.pantry,
    required this.actual,
    required this.chat,
    required this.memory,
    required this.dataUpdatedAt,
    this.memoryProposals = const [],
    this.plan,
    this.review,
    this.busy = false,
    this.syncing = false,
    this.lastSyncedAt,
    this.error,
  });

  final UserProfile profile;
  final List<PantryItem> pantry;
  final DailyPlan? plan;
  final List<ActualIntake> actual;
  final DailyReview? review;
  final List<ChatMessage> chat;
  final UserMemory memory;
  final List<MemoryProposal> memoryProposals;
  final DateTime dataUpdatedAt;
  final bool busy;
  final bool syncing;
  final DateTime? lastSyncedAt;
  final String? error;

  NutritionState copyWith({
    UserProfile? profile,
    List<PantryItem>? pantry,
    DailyPlan? plan,
    List<ActualIntake>? actual,
    DailyReview? review,
    List<ChatMessage>? chat,
    UserMemory? memory,
    List<MemoryProposal>? memoryProposals,
    DateTime? dataUpdatedAt,
    bool? busy,
    bool? syncing,
    DateTime? lastSyncedAt,
    String? error,
    bool clearError = false,
  }) =>
      NutritionState(
        profile: profile ?? this.profile,
        pantry: pantry ?? this.pantry,
        plan: plan ?? this.plan,
        actual: actual ?? this.actual,
        review: review ?? this.review,
        chat: chat ?? this.chat,
        memory: memory ?? this.memory,
        memoryProposals: memoryProposals ?? this.memoryProposals,
        dataUpdatedAt: dataUpdatedAt ?? this.dataUpdatedAt,
        busy: busy ?? this.busy,
        syncing: syncing ?? this.syncing,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        error: clearError ? null : error ?? this.error,
      );
}

class NutritionCubit extends Cubit<NutritionState> {
  NutritionCubit({
    required AgentApi api,
    required LocalStore store,
    required StoredData initial,
    RemoteStore? remote,
  })  : _api = api,
        _store = store,
        _remote = remote,
        super(_stateFrom(initial));

  final AgentApi _api;
  final LocalStore _store;
  final RemoteStore? _remote;
  static const _uuid = Uuid();

  bool get remoteEnabled => _remote != null;

  Future<void> initialize() async {
    if (_remote != null) await syncNow();
    if (state.pantry.isEmpty) await _seedDefaults();
  }

  Future<void> _seedDefaults() async {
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
    await _persist();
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
    await _persist();
  }

  Future<void> updateProfile(UserProfile profile) async {
    emit(state.copyWith(profile: profile, clearError: true));
    await _persist();
  }

  Future<void> generatePlan() async => _guard(() async {
        final plan = await _api.createPlan(state.pantry, state.profile, state.memory);
        emit(state.copyWith(plan: plan, clearError: true));
        await _persist();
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
    await _persist();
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
    await _persist();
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
    await _persist();
    try {
      final answer = await _api.chat(
        message: message,
        history: pending,
        pantry: state.pantry,
        plan: state.plan,
        actual: state.actual,
        memory: state.memory,
        profile: state.profile,
      );
      final completed = [...pending, ChatMessage(role: 'assistant', content: answer.message)];
      emit(state.copyWith(
        chat: completed,
        memoryProposals: [...state.memoryProposals, ...answer.memoryProposals],
        busy: false,
        clearError: true,
      ));
      await _persist();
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
    await _persist();
  }

  void rejectMemory(MemoryProposal proposal) {
    emit(state.copyWith(memoryProposals: _withoutProposal(proposal), clearError: true));
  }

  Future<void> syncNow() async {
    final remote = _remote;
    if (remote == null || state.syncing) return;
    emit(state.copyWith(syncing: true, clearError: true));
    try {
      final local = _snapshot();
      final serverData = await remote.load();
      if (serverData != null && (!local.hasUserData || serverData.updatedAt.isAfter(local.updatedAt))) {
        emit(_stateFrom(serverData, syncing: true));
        await _store.save(serverData);
      } else if (local.hasUserData) {
        await remote.save(local);
      }
      emit(state.copyWith(syncing: false, lastSyncedAt: DateTime.now(), clearError: true));
    } catch (error) {
      emit(state.copyWith(syncing: false, error: '服务器同步失败，本机数据已保留：$error'));
    }
  }

  List<MemoryProposal> _withoutProposal(MemoryProposal proposal) => state.memoryProposals
      .where((item) => item.kind != proposal.kind || item.value != proposal.value)
      .toList();

  static void _addUnique(List<String> target, String value) {
    if (!target.any((item) => item.toLowerCase() == value.toLowerCase())) target.add(value);
  }

  Future<void> _persist() async {
    final data = _snapshot(updatedAt: DateTime.now().toUtc());
    emit(state.copyWith(dataUpdatedAt: data.updatedAt));
    await _store.save(data);
    final remote = _remote;
    if (remote == null) return;
    emit(state.copyWith(syncing: true));
    try {
      await remote.save(data);
      emit(state.copyWith(syncing: false, lastSyncedAt: DateTime.now(), clearError: true));
    } catch (error) {
      emit(state.copyWith(syncing: false, error: '已保存到设备，服务器同步稍后重试：$error'));
    }
  }

  StoredData _snapshot({DateTime? updatedAt}) => StoredData(
        profile: state.profile,
        pantry: state.pantry,
        plan: state.plan,
        actual: state.actual,
        chat: state.chat,
        memory: state.memory,
        updatedAt: updatedAt ?? state.dataUpdatedAt,
      );

  Future<void> _guard(Future<void> Function() action) async {
    emit(state.copyWith(busy: true, clearError: true));
    try {
      await action();
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, error: error.toString()));
    }
  }

  static NutritionState _stateFrom(StoredData data, {bool syncing = false}) => NutritionState(
        profile: data.profile,
        pantry: data.pantry,
        plan: data.plan,
        actual: data.actual,
        chat: data.chat,
        memory: data.memory,
        dataUpdatedAt: data.updatedAt,
        syncing: syncing,
      );
}
