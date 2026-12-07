import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../engine/scientific_math_engine.dart';

class AiMathResponse {
  final String summary;
  final String? executableExpression;
  final List<String> steps;
  final String? answerNote;
  final String? modelUsed;

  const AiMathResponse({
    required this.summary,
    this.executableExpression,
    this.steps = const [],
    this.answerNote,
    this.modelUsed,
  });

  factory AiMathResponse.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'];
    return AiMathResponse(
      summary: (json['summary'] ?? '').toString(),
      executableExpression: json['executable_expression'] is String &&
              (json['executable_expression'] as String).trim().isNotEmpty
          ? (json['executable_expression'] as String).trim()
          : null,
      steps: rawSteps is List
          ? rawSteps.map((step) => step.toString()).toList()
          : rawSteps == null
              ? const []
              : [rawSteps.toString()],
      answerNote: json['answer_note']?.toString(),
      modelUsed: json['model_used']?.toString(),
    );
  }
}

class GeminiAiService {
  // The proxy URL is public; the Gemini API key is stored only on the server.
  static const String _endpoint =
      'https://calculator-gemini-proxy.vercel.app/api/gemini';

  const GeminiAiService();

  Future<AiMathResponse> solveOrExplain({
    required String prompt,
    required String currentExpression,
    required String currentResult,
    required AngleUnit angleUnit,
    String modelMode = 'auto',
    Uint8List? imageBytes,
    String imageMimeType = 'image/jpeg',
  }) async {
    final response = await http
        .post(
          Uri.parse(_endpoint),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'prompt': prompt,
            'currentExpression': currentExpression,
            'currentResult': currentResult,
            'angleUnit': angleUnit.name,
            'aiModel': modelMode,
            if (imageBytes != null) 'imageBase64': base64Encode(imageBytes),
            if (imageBytes != null) 'imageMimeType': imageMimeType,
          }),
        )
        .timeout(const Duration(seconds: 90));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'The AI service could not complete the request.';
      try {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        message = body['error']?.toString() ?? message;
      } catch (_) {
        // Keep the generic message if the server response is not JSON.
      }
      throw Exception(message);
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return AiMathResponse.fromJson(decoded);
  }
}
