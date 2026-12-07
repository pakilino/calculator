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

class GeminiAiService {
  static const String _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent';

  final String apiKey;

  const GeminiAiService({required this.apiKey});

  Future<AiMathResponse> solveOrExplain({
    required String prompt,
    required String currentExpression,
    required String currentResult,
    required AngleUnit angleUnit,
    Uint8List? imageBytes,
    String imageMimeType = 'image/jpeg',
  }) async {
    if (apiKey.trim().isEmpty) {
      throw Exception(
        'Missing Gemini API key. Tap the key icon in the top bar to enter one.',
      );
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

    final parts = <Map<String, dynamic>>[
      {'text': '$instructions\n$userText'},
    ];

    if (imageBytes != null) {
      parts.add({
        'inlineData': {
          'mimeType': imageMimeType,
          'data': base64Encode(imageBytes),
        },
      });
    }

    final response = await http
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey.trim(),
          },
          body: jsonEncode({
            'contents': [
              {'role': 'user', 'parts': parts},
            ],
            'generationConfig': {
              'responseMimeType': 'application/json',
              'temperature': 0.2,
              'maxOutputTokens': 1800,
            },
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
      throw Exception('Gemini API error (${response.statusCode}): $message');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? [];
    if (candidates.isEmpty) {
      throw Exception('Gemini did not return an answer. Please try again.');
    }

    final candidate = candidates.first as Map<String, dynamic>;
    final content = candidate['content'] as Map<String, dynamic>? ?? {};
    final responseParts = content['parts'] as List<dynamic>? ?? [];
    final outputText = responseParts
        .whereType<Map<String, dynamic>>()
        .where((part) => part['text'] is String)
        .map((part) => part['text'] as String)
        .join('\n')
        .trim();

    if (outputText.isEmpty) {
      throw Exception('Gemini returned an empty answer. Please try again.');
    }

    try {
      final parsed = jsonDecode(outputText) as Map<String, dynamic>;
      return AiMathResponse.fromJson(parsed);
    } on FormatException {
      throw Exception(
        'Gemini returned an answer in an unexpected format. Please try again.',
      );
    }
  }
}
