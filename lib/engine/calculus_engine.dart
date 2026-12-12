import 'dart:math' as math;

/// Symbolic polynomial calculus for expressions in one variable.
/// Supports +, -, *, / by constants, parentheses, and non-negative integer powers.
class CalculusEngine {
  String differentiate(String expression, {String variable = 'x'}) {
    final polynomial = _PolynomialParser(expression, variable).parse();
    final derivative = <int, double>{};
    for (final entry in polynomial.terms.entries) {
      if (entry.key > 0) {
        derivative[entry.key - 1] = entry.value * entry.key;
      }
    }
    return _format(derivative, variable);
  }

  String integrate(String expression, {String variable = 'x'}) {
    final polynomial = _PolynomialParser(expression, variable).parse();
    final integral = <int, double>{};
    for (final entry in polynomial.terms.entries) {
      integral[entry.key + 1] = entry.value / (entry.key + 1);
    }
    final result = _format(integral, variable);
    return result == '0' ? 'C' : '$result + C';
  }

  double definiteIntegral(
    String expression,
    double lower,
    double upper, {
    String variable = 'x',
  }) {
    final polynomial = _PolynomialParser(expression, variable).parse();
    double antiderivative(double x) {
      var total = 0.0;
      for (final entry in polynomial.terms.entries) {
        total += entry.value * math.pow(x, entry.key + 1).toDouble() / (entry.key + 1);
      }
      return total;
    }

    return antiderivative(upper) - antiderivative(lower);
  }

  /// Solves a single-variable linear or quadratic polynomial equation.
  /// Examples: 2x + 5 = 15, x^2 - 5x + 6 = 0.
  String solveEquation(String equation, {String variable = 'x'}) {
    final parts = equation.split('=');
    if (parts.length != 2 || parts.any((part) => part.trim().isEmpty)) {
      throw const FormatException('Enter one complete equation containing exactly one = sign');
    }
    final left = _PolynomialParser(parts[0], variable).parse();
    final right = _PolynomialParser(parts[1], variable).parse();
    final difference = left - right;
    final terms = difference.terms;
    final degree = terms.keys.fold<int>(0, (current, power) => power > current ? power : current);
    final a = terms[2] ?? 0.0;
    final b = terms[1] ?? 0.0;
    final c = terms[0] ?? 0.0;

    if (degree == 0) {
      if (c.abs() < 1e-10) return 'All real numbers are solutions';
      return 'No solution';
    }
    if (degree == 1) {
      if (b.abs() < 1e-12) return 'No solution';
      return '$variable = ${_number(-c / b)}';
    }
    if (degree == 2) {
      if (a.abs() < 1e-12) {
        if (b.abs() < 1e-12) return c.abs() < 1e-10
            ? 'All real numbers are solutions'
            : 'No solution';
        return '$variable = ${_number(-c / b)}';
      }
      final discriminant = b * b - 4 * a * c;
      if (discriminant < -1e-10) {
        return 'No real solutions';
      }
      if (discriminant.abs() <= 1e-10) {
        return '$variable = ${_number(-b / (2 * a))}';
      }
      final root = math.sqrt(discriminant);
      final first = (-b - root) / (2 * a);
      final second = (-b + root) / (2 * a);
      final roots = [first, second]..sort();
      return '$variable = ${_number(roots[0])}, $variable = ${_number(roots[1])}';
    }
    throw const FormatException('This solver currently supports linear and quadratic equations only');
  }

  String _format(Map<int, double> terms, String variable) {
    final keys = terms.keys.toList()..sort((a, b) => b.compareTo(a));
    final parts = <String>[];
    for (final power in keys) {
      final coefficient = terms[power]!;
      if (coefficient.abs() < 1e-12) continue;
      final absCoefficient = coefficient.abs();
      final coefficientText = (power > 0 && (absCoefficient - 1).abs() < 1e-12)
          ? ''
          : _number(absCoefficient);
      final variableText = power == 0
          ? ''
          : power == 1
              ? variable
              : '$variable^$power';
      final term = '$coefficientText$variableText';
      if (parts.isEmpty) {
        parts.add(coefficient < 0 ? '-$term' : term);
      } else {
        parts.add(coefficient < 0 ? '- $term' : '+ $term');
      }
    }
    return parts.isEmpty ? '0' : parts.join(' ');
  }

  String _number(double value) {
    if ((value - value.roundToDouble()).abs() < 1e-10) {
      return value.round().toString();
    }
    return value.toStringAsPrecision(8).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
}

class _Polynomial {
  final Map<int, double> terms;
  _Polynomial(Map<int, double> values)
      : terms = Map<int, double>.fromEntries(
          values.entries.where((entry) => entry.value.abs() > 1e-12),
        );

  factory _Polynomial.constant(double value) => _Polynomial({if (value != 0) 0: value});
  factory _Polynomial.variable() => _Polynomial({1: 1});

  _Polynomial operator +( _Polynomial other) {
    final result = Map<int, double>.from(terms);
    for (final entry in other.terms.entries) {
      result[entry.key] = (result[entry.key] ?? 0) + entry.value;
    }
    return _Polynomial(result);
  }

  _Polynomial operator -(_Polynomial other) => this + other.scale(-1);

  _Polynomial scale(double factor) =>
      _Polynomial({for (final entry in terms.entries) entry.key: entry.value * factor});

  _Polynomial operator *(_Polynomial other) {
    final result = <int, double>{};
    for (final a in terms.entries) {
      for (final b in other.terms.entries) {
        final power = a.key + b.key;
        result[power] = (result[power] ?? 0) + a.value * b.value;
      }
    }
    return _Polynomial(result);
  }

  _Polynomial divideBy(double value) {
    if (value == 0) throw const FormatException('Division by zero in polynomial');
    return scale(1 / value);
  }

  _Polynomial pow(int exponent) {
    if (exponent < 0 || exponent > 12) {
      throw const FormatException('Polynomial powers must be between 0 and 12');
    }
    var result = _Polynomial.constant(1);
    for (var i = 0; i < exponent; i++) {
      result = result * this;
    }
    return result;
  }

  double? get constantValue =>
      terms.keys.every((key) => key == 0) ? (terms[0] ?? 0) : null;
}

class _PolynomialParser {
  final String input;
  final String variable;
  late final List<String> tokens;
  int position = 0;

  _PolynomialParser(String source, this.variable) : input = source {
    if (variable.isEmpty || !RegExp(r'^[A-Za-z]$').hasMatch(variable)) {
      throw const FormatException('Variable must be one letter');
    }
    final compact = input.replaceAll(' ', '');
    final raw = RegExp(r'(?:\d+(?:\.\d*)?|\.\d+)|[A-Za-z]+|[()+\-*/^]')
        .allMatches(compact)
        .map((match) => match.group(0)!)
        .toList();
    if (raw.join() != compact || raw.isEmpty) {
      throw const FormatException('Use a polynomial expression with numbers and one variable');
    }
    tokens = [];
    for (var i = 0; i < raw.length; i++) {
      if (tokens.isNotEmpty) {
        final previous = tokens.last;
        final current = raw[i];
        final prevCanEnd = _isNumber(previous) || previous == variable || previous == ')';
        final currentCanStart = _isNumber(current) || current == variable || current == '(';
        if (prevCanEnd && currentCanStart) tokens.add('*');
      }
      tokens.add(raw[i]);
    }
  }

  _Polynomial parse() {
    final result = _addSub();
    if (position != tokens.length) {
      throw const FormatException('Unexpected token in polynomial expression');
    }
    return result;
  }

  _Polynomial _addSub() {
    var value = _multiply();
    while (_peek == '+' || _peek == '-') {
      final op = tokens[position++];
      final right = _multiply();
      value = op == '+' ? value + right : value - right;
    }
    return value;
  }

  _Polynomial _multiply() {
    var value = _unary();
    while (_peek == '*' || _peek == '/') {
      final op = tokens[position++];
      final right = _unary();
      if (op == '*') {
        value = value * right;
      } else {
        final divisor = right.constantValue;
        if (divisor == null) {
          throw const FormatException('Polynomial division is supported only by constants');
        }
        value = value.divideBy(divisor);
      }
    }
    return value;
  }

  _Polynomial _unary() {
    if (_peek == '+') {
      position++;
      return _unary();
    }
    if (_peek == '-') {
      position++;
      return _unary().scale(-1);
    }
    return _power();
  }

  _Polynomial _power() {
    final base = _primary();
    if (_peek == '^') {
      position++;
      final exponent = _unary().constantValue;
      if (exponent == null || exponent != exponent.roundToDouble()) {
        throw const FormatException('Polynomial powers must be whole numbers');
      }
      return base.pow(exponent.toInt());
    }
    return base;
  }

  _Polynomial _primary() {
    final token = _peek;
    if (token == null) throw const FormatException('Incomplete expression');
    position++;
    if (token == '(') {
      final value = _addSub();
      if (_peek != ')') throw const FormatException('Missing closing parenthesis');
      position++;
      return value;
    }
    if (token == variable) return _Polynomial.variable();
    if (_isNumber(token)) return _Polynomial.constant(double.parse(token));
    throw FormatException('Only the variable "$variable" is supported for polynomial calculus');
  }

  String? get _peek => position < tokens.length ? tokens[position] : null;
  bool _isNumber(String value) => double.tryParse(value) != null;
}
