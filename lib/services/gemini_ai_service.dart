import 'dart:convert';
import 'package:http/http.dart' as http;
import '../engine/scientific_math_engine.dart';

class AiMathResponse {
  final String summary;
  final String? executableExpression;
  final List<String> steps;
  final String? answerNote;

  const AiMathResponse({
    required this.summary,
    this.executableExpression,
    this.steps = const [],
    this.answerNote,
  });

  factory AiMathResponse.fromJson(Map<String, dynamic> json) {
    return AiMathResponse(
      summary: (json['summary'] ?? '').toString(),
      executableExpression: (json['executable_expression'] is String &&
              (json['executable_expression'] as String).trim().isNotEmpty)
          ? (json['executable_expression'] as String).trim()
          : null,
      steps: (json['steps'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      answerNote: json['answer_note']?.toString(),
    );
  }
}

class GeminiAiService {
  static const String _model = 'gemini-2.5-flash';
  static const String _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent';

  final String apiKey;

  const GeminiAiService({required this.apiKey});

  bool get hasKey => apiKey.trim().isNotEmpty;

  Future<AiMathResponse> solveOrExplain({
    required String prompt,
    required String currentExpression,
    required String currentResult,
    required AngleUnit angleUnit,
  }) async {
    if (!hasKey) {
      throw Exception(
        'Missing Gemini API key. Tap the key icon in the top bar to add one.',
      );
    }

    final systemPrompt = '''
You are an expert scientific mathematics, physics, chemistry, and engineering assistant embedded inside a Dart scientific calculator.

The calculator engine supports ONLY these exact tokens and functions:
- Operators: +, -, *, /, ^, mod, !, % (postfix divide by 100)
- Constants: pi, e, phi, Ans
- Functions: sin(x), cos(x), tan(x), csc(x), sec(x), cot(x), asin(x), acos(x), atan(x), sinh(x), cosh(x), tanh(x), asinh(x), acosh(x), atanh(x), ln(x), log(x) [base 10], log2(x), logBase(b, x), exp(x), sqrt(x), cbrt(x), root(n, x), abs(x), floor(x), ceil(x), round(x), nCr(n, r), nPr(n, r), gcd(a, b), lcm(a, b)
- Current angle mode: ${angleUnit.name.toUpperCase()}

Respond strictly with valid JSON matching this schema:
{
  "summary": "Clear, concise answer or explanation.",
  "executable_expression": "A valid calculator expression using ONLY the supported syntax above if the problem produces a numerical calculation (e.g., '5000 * (1 + 0.065 / 12)^(12 * 8)'), or null if purely conceptual/symbolic.",
  "steps": ["Step 1...", "Step 2..."],
  "answer_note": "Units, domain notes, or symbolic answer if applicable (or null)."
}
''';

    final userContext = '''
Calculator context:
- Current expression: "${currentExpression.isEmpty ? 'none' : currentExpression}"
- Current display result: "${currentResult.isEmpty ? 'none' : currentResult}"
- Angle unit: ${angleUnit.name.toUpperCase()}

User request: $prompt
''';

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey.trim(),
      },
      body: jsonEncode({
        'system_instruction': {
          'parts': [
            {'text': systemPrompt}
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': userContext}
            ],
          }
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
        },
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('No response returned by Gemini.');
    }

    final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
    final text = parts?.isNotEmpty == true ? parts![0]['text']?.toString() : null;
    if (text == null || text.trim().isEmpty) {
      throw Exception('Empty response from Gemini.');
    }

    final jsonMap = jsonDecode(text) as Map<String, dynamic>;
    return AiMathResponse.fromJson(jsonMap);
  }
}
