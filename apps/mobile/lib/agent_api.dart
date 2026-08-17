import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'models.dart';

class AgentApi {
  AgentApi({required this.baseUrl, http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Future<DailyPlan> createPlan(List<PantryItem> pantry) async {
    final body = {
      'date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      'profile': {
        'targetKcal': 1800,
        'goal': 'maintain',
        'allergies': <String>[],
        'dislikes': <String>[],
      },
      'pantry': pantry.map((item) => item.toJson()).toList(),
      'memory': {
        'preferences': <String>[],
        'avoidances': <String>[],
        'notes': <String>[],
      },
    };
    final json = await _post('/v1/plan', body);
    return DailyPlan.fromJson((json['plan'] as Map).cast<String, dynamic>());
  }

  Future<DailyReview> review(DailyPlan plan, List<ActualIntake> actual) async {
    final json = await _post('/v1/review', {
      'plan': plan.toJson(),
      'actual': actual.map((item) => item.toJson()).toList(),
    });
    return DailyReview.fromJson((json['review'] as Map).cast<String, dynamic>());
  }

  Future<ChatReply> chat({
    required String message,
    required List<ChatMessage> history,
    required List<PantryItem> pantry,
    required DailyPlan? plan,
    required List<ActualIntake> actual,
    required UserMemory memory,
  }) async {
    final json = await _post('/v1/chat', {
      'message': message,
      'history': history.map((item) => item.toJson()).toList(),
      'context': {
        'profile': {
          'targetKcal': 1800,
          'goal': 'maintain',
          'allergies': <String>[],
          'dislikes': <String>[],
        },
        'pantry': pantry.map((item) => item.toJson()).toList(),
        if (plan != null) 'plan': plan.toJson(),
        'actual': actual.map((item) => item.toJson()).toList(),
        'memory': memory.toJson(),
      },
    });
    return ChatReply(
      message: json['message'] as String,
      memoryProposals: (json['memoryProposals'] as List? ?? const [])
          .map((item) => MemoryProposal.fromJson((item as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<Json> _post(String path, Object body) async {
    final response = await _client.post(
      Uri.parse('$baseUrl$path'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode(body),
    );
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AgentApiException(decoded['error']?.toString() ?? 'HTTP ${response.statusCode}');
    }
    return decoded;
  }
}

class ChatReply {
  const ChatReply({required this.message, required this.memoryProposals});
  final String message;
  final List<MemoryProposal> memoryProposals;
}

class AgentApiException implements Exception {
  const AgentApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
