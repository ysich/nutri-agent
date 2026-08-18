import 'dart:convert';

import 'package:hive_ce/hive.dart';

import 'models.dart';

class StoredData {
  const StoredData({
    required this.profile,
    required this.pantry,
    required this.actual,
    required this.chat,
    required this.memory,
    required this.updatedAt,
    this.plan,
  });

  factory StoredData.empty() => StoredData(
        profile: const UserProfile.defaults(),
        pantry: const [],
        actual: const [],
        chat: const [],
        memory: const UserMemory.empty(),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  final UserProfile profile;
  final List<PantryItem> pantry;
  final DailyPlan? plan;
  final List<ActualIntake> actual;
  final List<ChatMessage> chat;
  final UserMemory memory;
  final DateTime updatedAt;

  bool get hasUserData => pantry.isNotEmpty || plan != null || actual.isNotEmpty || chat.isNotEmpty ||
      memory.preferences.isNotEmpty || memory.avoidances.isNotEmpty || memory.notes.isNotEmpty;

  StoredData copyWith({DateTime? updatedAt}) => StoredData(
        profile: profile,
        pantry: pantry,
        plan: plan,
        actual: actual,
        chat: chat,
        memory: memory,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Json toJson() => {
        'version': 1,
        'profile': profile.toJson(),
        'pantry': pantry.map((item) => item.toJson()).toList(),
        if (plan != null) 'plan': plan!.toJson(),
        'actual': actual.map((item) => item.toJson()).toList(),
        'chat': chat.map((item) => item.toJson()).toList(),
        'memory': memory.toJson(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory StoredData.fromJson(Json json) => StoredData(
        profile: json['profile'] is Map
            ? UserProfile.fromJson((json['profile'] as Map).cast<String, dynamic>())
            : const UserProfile.defaults(),
        pantry: _list(json['pantry'], PantryItem.fromJson),
        plan: json['plan'] is Map ? DailyPlan.fromJson((json['plan'] as Map).cast<String, dynamic>()) : null,
        actual: _list(json['actual'], ActualIntake.fromJson),
        chat: _list(json['chat'], ChatMessage.fromJson),
        memory: json['memory'] is Map
            ? UserMemory.fromJson((json['memory'] as Map).cast<String, dynamic>())
            : const UserMemory.empty(),
        updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toUtc() ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
}

class LocalStore {
  const LocalStore(this.box, {required this.ownerId});

  final Box<String> box;
  final String ownerId;

  String get _snapshotKey => 'snapshot:$ownerId';

  StoredData load() {
    final snapshot = _decodeObject(box.get(_snapshotKey), StoredData.fromJson);
    if (snapshot != null) return snapshot;
    if (ownerId == 'guest') return _loadLegacy();
    return StoredData.empty();
  }

  Future<void> save(StoredData data) => box.put(_snapshotKey, jsonEncode(data.toJson()));

  StoredData _loadLegacy() {
    final pantry = _decodeList(box.get('pantry'), PantryItem.fromJson);
    final plan = _decodeObject(box.get('plan'), DailyPlan.fromJson);
    final actual = _decodeList(box.get('actual'), ActualIntake.fromJson);
    final chat = _decodeList(box.get('chat'), ChatMessage.fromJson);
    final memory = _decodeObject(box.get('memory'), UserMemory.fromJson) ?? const UserMemory.empty();
    final hasLegacy = pantry.isNotEmpty || plan != null || actual.isNotEmpty || chat.isNotEmpty;
    return StoredData(
      profile: const UserProfile.defaults(),
      pantry: pantry,
      plan: plan,
      actual: actual,
      chat: chat,
      memory: memory,
      updatedAt: hasLegacy ? DateTime.now().toUtc() : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

List<T> _list<T>(dynamic raw, T Function(Json) decode) {
  if (raw is! List) return [];
  try {
    return raw.map((item) => decode((item as Map).cast<String, dynamic>())).toList();
  } catch (_) {
    return [];
  }
}

List<T> _decodeList<T>(String? raw, T Function(Json) decode) {
  if (raw == null) return [];
  try {
    return _list(jsonDecode(raw), decode);
  } catch (_) {
    return [];
  }
}

T? _decodeObject<T>(String? raw, T Function(Json) decode) {
  if (raw == null) return null;
  try {
    return decode((jsonDecode(raw) as Map).cast<String, dynamic>());
  } catch (_) {
    return null;
  }
}
