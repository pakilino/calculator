import 'dart:convert';
import 'dart:typed_data';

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
    );
  }
}

class ChatGptAiService {
  static const String _endpoint = 'https://api.openai.com/v1/responses';
  static const String _model = 'gpt-4.1-mini';

  final String apiKey;

  const ChatGptAiService({required this.apiKey});

  Future<AiMathResponse> solveOrExplain({
    required String prompt,
    required String currentExpression,
    required String currentResult,
    required AngleUnit angleUnit,
    Uint8List? imageBytes,
    String imageMimeType = 'image/jpeg',
  }) async {
    if (apiKey.trim().isEmpty) {
      throw Exception('Missing OpenAI API key. Tap the key icon in the top bar to enter one.');
    }

    const supportedSyntax = '''
Operators: +, -, *, /, ^, mod, !, % (postfix divide by 100).
Constants: pi, e, phi, Ans.
Functions: sin, cos, tan, csc, sec, cot, asin, acos, atan, sinh, cosh,
tanh, asinh, acosh, atanh, ln, log (base 10), log2, logBase(b, x),
exp, sqrt, cbrt, root(n, x), abs, floor, ceil, round, nCr, nPr, gcd, lcm.
''';

    final instructions = '''
You are SciVision AI, a careful educational mathematics, science, and
general-subject tutor inside a scientific calculator.

Read the student's question carefully. If an image is supplied, transcribe
the visible question faithfully before answering. Solve it accurately and
explain the reasoning in clear numbered steps suitable for a student.
For mathematics and science, show the working, formulas, units, and relevant
assumptions. If the image is blurry or information is missing, say exactly
what needs clarification; never invent missing details.

The calculator's executable expression syntax is limited to:
$supportedSyntax
Current angle mode: ${angleUnit.name.toUpperCase()}.

Return only a valid JSON object with these keys:
{
  "summary": "Concise final answer or explanation",
  "executable_expression": "A valid expression using only the supported calculator syntax, or null if no numeric expression applies",
  "steps": ["Step 1", "Step 2"],
  "answer_note": "Units, assumptions, or other important note, or null"
}
Only provide executable_expression when it is a complete, safe-to-evaluate expression that represents the numeric calculation. Do not put symbolic variables into it.
''';

    final userText = '''
Calculator context:
- Current expression: ${currentExpression.isEmpty ? 'none' : currentExpression}
- Current display result: ${currentResult.isEmpty ? 'none' : currentResult}
- Angle mode: ${angleUnit.name.toUpperCase()}

Student request: $prompt
''';

    final content = <Map<String, dynamic>>[
      {'type': 'input_text', 'text': userText},
    ];

    if (imageBytes != null) {
      content.add({
        'type': 'input_image',
        'image_url': 'data:$imageMimeType;base64,${base64Encode(imageBytes)}',
        'detail': 'high',
      });
    }

    final response = await http
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${apiKey.trim()}',
          },
          body: jsonEncode({
            'model': _model,
            'instructions': instructions,
            'input': [
              {'role': 'user', 'content': content},
            ],
            'text': {
              'format': {'type': 'json_object'},
            },
            'max_output_tokens': 1800,
            'store': false,
          }),
        )
        .timeout(const Duration(seconds: 90));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Request failed.';
      try {
        final errorBody = jsonDecode(response.body) as Map<String, dynamic>;
        message = errorBody['error']?['message']?.toString() ?? message;
      } catch (_) {
        message = response.body;
      }
      throw Exception('OpenAI API error (${response.statusCode}): $message');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    String? outputText = decoded['output_text']?.toString();

    if (outputText == null || outputText.trim().isEmpty) {
      final output = decoded['output'] as List<dynamic>? ?? [];
      for (final item in output) {
        if (item is! Map<String, dynamic> || item['type'] != 'message') continue;
        final parts = item['content'] as List<dynamic>? ?? [];
        for (final part in parts) {
          if (part is Map<String, dynamic> && part['type'] == 'output_text') {
            outputText = part['text']?.toString();
            if (outputText != null && outputText.trim().isNotEmpty) break;
          }
        }
        if (outputText != null && outputText.trim().isNotEmpty) break;
      }
    }

    if (outputText == null || outputText.trim().isEmpty) {
      throw Exception('OpenAI returned an empty answer. Please try again.');
    }

    try {
      final parsed = jsonDecode(outputText) as Map<String, dynamic>;
      return AiMathResponse.fromJson(parsed);
    } on FormatException {
      throw Exception('OpenAI returned an answer in an unexpected format. Please try again.');
    }
  }
}
