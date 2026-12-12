import 'package:flutter_test/flutter_test.dart';
import 'package:ai_scientific_calculator/engine/calculus_engine.dart';
import 'package:ai_scientific_calculator/engine/scientific_math_engine.dart';

void main() {
  group('Stage 2 scientific math', () {
    final engine = ScientificMathEngine();

    test('rounds to a requested number of decimal places', () {
      expect(engine.evaluate('round(4.678, 2)'), closeTo(4.68, 1e-10));
      expect(engine.evaluate('round(4.678)'), closeTo(5, 1e-10));
    });

    test('calculates logarithms to any valid base', () {
      expect(engine.evaluate('logbase(2, 8)'), closeTo(3, 1e-10));
      expect(engine.evaluate('logbase(3, 81)'), closeTo(4, 1e-10));
    });
  });

  group('Polynomial calculus', () {
    final calculus = CalculusEngine();

    test('differentiates a polynomial', () {
      expect(calculus.differentiate('x^3 - 2x + 4'), '3x^2 - 2');
    });

    test('integrates a polynomial and includes the constant', () {
      expect(calculus.integrate('2x + 4'), 'x^2 + 4x + C');
    });

    test('evaluates a definite polynomial integral', () {
      expect(calculus.definiteIntegral('x^2', 0, 3), closeTo(9, 1e-10));
    });

    test('rejects non-polynomial expressions clearly', () {
      expect(
        () => calculus.differentiate('sin(x)'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Algebraic equation solver', () {
    final calculus = CalculusEngine();

    test('solves a linear equation', () {
      expect(calculus.solveEquation('2x + 5 = 15'), 'x = 5');
    });

    test('solves a quadratic equation with two real roots', () {
      expect(calculus.solveEquation('x^2 - 5x + 6 = 0'), 'x = 2, x = 3');
    });

    test('handles a repeated quadratic root', () {
      expect(calculus.solveEquation('x^2 - 4x + 4 = 0'), 'x = 2');
    });

    test('reports no real roots for a negative discriminant', () {
      expect(calculus.solveEquation('x^2 + 1 = 0'), 'No real solutions');
    });

    test('rejects equations above quadratic degree', () {
      expect(
        () => calculus.solveEquation('x^3 - 1 = 0'),
        throwsA(isA<FormatException>()),
      );
    });
  });

}
