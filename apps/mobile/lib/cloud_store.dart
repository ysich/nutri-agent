import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_store.dart';

class CloudStore {
  const CloudStore({required this.client, required this.userId});

  final SupabaseClient client;
  final String userId;

  Future<StoredData?> load() async {
    final row = await client
        .from('user_snapshots')
        .select('payload, updated_at')
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null || row['payload'] is! Map) return null;
    final payload = (row['payload'] as Map).cast<String, dynamic>();
    payload['updatedAt'] ??= row['updated_at'];
    return StoredData.fromJson(payload);
  }

  Future<void> save(StoredData data) => client.from('user_snapshots').upsert({
        'user_id': userId,
        'payload': data.toJson(),
        'updated_at': data.updatedAt.toUtc().toIso8601String(),
      });
}
