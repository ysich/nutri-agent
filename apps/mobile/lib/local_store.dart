import 'dart:convert';

import 'package:hive_ce/hive.dart';

import 'models.dart';

class StoredData {
  const StoredData({
    required this.pantry,
    required this.actual,
    required this.chat,
    required this.memory,
    this.plan,
  });

  final List<PantryItem> pantry;
  final DailyPlan? plan;
  final List<ActualIntake> actual;
  final List<ChatMessage> chat;
  final UserMemory memory;
}

class LocalStore {
  const LocalStore(this.box);
  final Box<String> box;

  StoredData load() => StoredData(
        pantry: _list('pantry', PantryItem.fromJson),
        plan: _object('plan', DailyPlan.fromJson),
        actual: _list('actual', ActualIntake.fromJson),
        chat: _list('chat', ChatMessage.fromJson),
        memory: _object('memory', UserMemory.fromJson) ?? const UserMemory.empty(),
      );

  Future<void> savePantry(List<PantryItem> value) => _saveList('pantry', value.map((item) => item.toJson()));
  Future<void> savePlan(DailyPlan value) => box.put('plan', jsonEncode(value.toJson()));
  Future<void> saveActual(List<ActualIntake> value) => _saveList('actual', value.map((item) => item.toJson()));
  Future<void> saveChat(List<ChatMessage> value) => _saveList('chat', value.map((item) => item.toJson()));
  Future<void> saveMemory(UserMemory value) => box.put('memory', jsonEncode(value.toJson()));

  List<T> _list<T>(String key, T Function(Json) decode) {
    final raw = box.get(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((item) => decode((item as Map).cast<String, dynamic>())).toList();
    } catch (_) {
      return [];
    }
  }

  T? _object<T>(String key, T Function(Json) decode) {
    final raw = box.get(key);
    if (raw == null) return null;
    try {
      return decode((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveList(String key, Iterable<Json> value) => box.put(key, jsonEncode(value.toList()));
}
