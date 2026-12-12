import 'dart:math' as math;

enum AngleUnit { deg, rad, grad }

class MathEvaluationException implements Exception {
  final String message;
  const MathEvaluationException(this.message);

  @override
  String toString() => message;
}

enum _TokenType {
  number,
  identifier,
  operator,
  lparen,
  rparen,
  comma,
}

class _Token {
  final _TokenType type;
  final String value;
  const _Token(this.type, this.value);
}

class ScientificMathEngine {
  static const Set<String> _constants = {'pi', 'π', 'e', 'phi', 'φ', 'ans', 'm'};

  static const Set<String> _functions = {
    'sin',
    'cos',
    'tan',
    'csc',
    'sec',
    'cot',
    'asin',
    'acos',
    'atan',
    'sinh',
    'cosh',
    'tanh',
    'asinh',
    'acosh',
    'atanh',
    'ln',
    'log',
    'log2',
    'exp',
    'sqrt',
    '√',
    'cbrt',
    'abs',
    'floor',
    'ceil',
    'round',
    'ncr',
    'npr',
    'gcd',
    'lcm',
    'root',
    'logbase',
  };

  double evaluate(
    String expression, {
    AngleUnit angleUnit = AngleUnit.deg,
    double ans = 0.0,
    double memory = 0.0,
  }) {
    final trimmed = expression.trim();
    if (trimmed.isEmpty) {
      throw const MathEvaluationException('Empty expression');
    }

    final rawTokens = _tokenize(trimmed);
    if (rawTokens.isEmpty) {
      throw const MathEvaluationException('Empty expression');
    }

    final tokens = _insertImplicitMultiplication(rawTokens);
    final parser = _Parser(
      tokens: tokens,
      angleUnit: angleUnit,
      ans: ans,
      memory: memory,
    );
    final result = parser.parse();

    if (result.isNaN || result.isInfinite) {
      throw const MathEvaluationException('Math error: undefined or infinite result');
    }

    return _cleanFloatingNoise(result);
  }

  static String formatNumber(double value) {
    final cleaned = _cleanFloatingNoise(value);
    if (cleaned == 0) return '0';

    final absVal = cleaned.abs();
    if (absVal >= 1e21 || (absVal > 0 && absVal < 1e-7)) {
      return cleaned
          .toStringAsExponential(8)
          .replaceAll(RegExp(r'\.?0+(?=e)'), '');
    }

    // Format up to 10 decimal places without trailing zeros.
    var str = cleaned.toStringAsFixed(10);
    if (str.contains('.')) {
      str = str.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    }
    if (str == '-0') return '0';

    final decimalIndex = str.indexOf('.');
    final integerPart = decimalIndex < 0 ? str : str.substring(0, decimalIndex);
    final decimalPart = decimalIndex < 0 ? '' : str.substring(decimalIndex);
    final sign = integerPart.startsWith('-') ? '-' : '';
    final digits = sign.isEmpty ? integerPart : integerPart.substring(1);
    final groupedDigits = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$sign$groupedDigits$decimalPart';
  }

  static double _cleanFloatingNoise(double value) {
    if (value.abs() < 1e-12) return 0.0;
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 1e-11) return rounded;
    return value;
  }

  List<_Token> _tokenize(String input) {
    final normalized = input
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-');

    final tokens = <_Token>[];
    var i = 0;

    while (i < normalized.length) {
      final ch = normalized[i];

      if (ch.trim().isEmpty) {
        i++;
        continue;
      }

      // Numbers (including scientific notation like 1.5e-4, but keeping 2e -> 2 * e)
      if (_isDigit(ch) || ch == '.') {
        final start = i;
        var hasDot = ch == '.';
        i++;

        while (i < normalized.length) {
          final c = normalized[i];
          if (_isDigit(c)) {
            i++;
          } else if (c == '.' && !hasDot) {
            hasDot = true;
            i++;
          } else {
            break;
          }
        }

        // Only consume scientific notation exponent if digits actually follow e/E.
        if (i < normalized.length &&
            (normalized[i] == 'e' || normalized[i] == 'E')) {
          var expIdx = i + 1;
          if (expIdx < normalized.length &&
              (normalized[expIdx] == '+' || normalized[expIdx] == '-')) {
            expIdx++;
          }
          if (expIdx < normalized.length && _isDigit(normalized[expIdx])) {
            i = expIdx;
            while (i < normalized.length && _isDigit(normalized[i])) {
              i++;
            }
          }
        }

        final numStr = normalized.substring(start, i);
        if (numStr == '.') {
          throw const MathEvaluationException('Invalid decimal point "."');
        }
        tokens.add(_Token(_TokenType.number, numStr));
        continue;
      }

      // Square root symbol as a dedicated identifier
      if (ch == '√') {
        tokens.add(const _Token(_TokenType.identifier, '√'));
        i++;
        continue;
      }

      // Greek constants
      if (ch == 'π' || ch == 'φ') {
        tokens.add(_Token(_TokenType.identifier, ch));
        i++;
        continue;
      }

      // Identifiers (functions, constants, mod)
      if (_isAlpha(ch)) {
        final start = i;
        i++;
        while (i < normalized.length &&
            (_isAlpha(normalized[i]) || _isDigit(normalized[i]))) {
          i++;
        }
        final ident = normalized.substring(start, i).toLowerCase();
        if (ident == 'mod') {
          tokens.add(const _Token(_TokenType.operator, 'mod'));
        } else {
          tokens.add(_Token(_TokenType.identifier, ident));
        }
        continue;
      }

      if ('+-*/^%!'.contains(ch)) {
        tokens.add(_Token(_TokenType.operator, ch));
        i++;
        continue;
      }

      if (ch == '(') {
        tokens.add(const _Token(_TokenType.lparen, '('));
        i++;
        continue;
      }

      if (ch == ')') {
        tokens.add(const _Token(_TokenType.rparen, ')'));
        i++;
        continue;
      }

      if (ch == ',') {
        tokens.add(const _Token(_TokenType.comma, ','));
        i++;
        continue;
      }

      throw MathEvaluationException('Unexpected character: "$ch"');
    }

    return tokens;
  }

  List<_Token> _insertImplicitMultiplication(List<_Token> tokens) {
    final result = <_Token>[];

    for (var i = 0; i < tokens.length; i++) {
      final curr = tokens[i];
      if (result.isNotEmpty) {
        final prev = result.last;
        final prevCanMultiply = prev.type == _TokenType.number ||
            prev.type == _TokenType.rparen ||
            (prev.type == _TokenType.operator &&
                (prev.value == '!' || prev.value == '%')) ||
            (prev.type == _TokenType.identifier &&
                _constants.contains(prev.value));

        final currCanMultiply = curr.type == _TokenType.number ||
            curr.type == _TokenType.identifier ||
            curr.type == _TokenType.lparen;

        // Do not insert '*' between a function name and its opening parenthesis, e.g. sin(30)
        final isFunctionCallParen = prev.type == _TokenType.identifier &&
            _functions.contains(prev.value) &&
            curr.type == _TokenType.lparen;

        if (prevCanMultiply && currCanMultiply && !isFunctionCallParen) {
          result.add(const _Token(_TokenType.operator, '*'));
        }
      }
      result.add(curr);
    }

    return result;
  }

  bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  bool _isAlpha(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        c == '_';
  }
}

class _Parser {
  final List<_Token> tokens;
  final AngleUnit angleUnit;
  final double ans;
  final double memory;
  int _pos = 0;

  _Parser({
    required this.tokens,
    required this.angleUnit,
    required this.ans,
    required this.memory,
  });

  _Token? get _current => _pos < tokens.length ? tokens[_pos] : null;

  double parse() {
    final value = _parseAddSub();
    if (_pos < tokens.length) {
      throw MathEvaluationException(
        'Unexpected token "${tokens[_pos].value}"',
      );
    }
    return value;
  }

  double _parseAddSub() {
    var left = _parseMulDivMod();
    while (_current?.type == _TokenType.operator &&
        (_current!.value == '+' || _current!.value == '-')) {
      final op = _current!.value;
      _pos++;
      final right = _parseMulDivMod();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double _parseMulDivMod() {
    var left = _parseUnary();
    while (_current?.type == _TokenType.operator &&
        (_current!.value == '*' ||
            _current!.value == '/' ||
            _current!.value == 'mod')) {
      final op = _current!.value;
      _pos++;
      final right = _parseUnary();
      if (op == '*') {
        left *= right;
      } else if (op == '/') {
        if (right == 0) {
          throw const MathEvaluationException('Division by zero');
        }
        left /= right;
      } else {
        if (right == 0) {
          throw const MathEvaluationException('Modulo by zero');
        }
        left = left % right;
      }
    }
    return left;
  }

  double _parseUnary() {
    if (_current?.type == _TokenType.operator &&
        (_current!.value == '+' || _current!.value == '-')) {
      final op = _current!.value;
      _pos++;
      final val = _parseUnary();
      return op == '-' ? -val : val;
    }
    return _parsePower();
  }

  double _parsePower() {
    final base = _parsePostfix();
    if (_current?.type == _TokenType.operator && _current!.value == '^') {
      _pos++;
      final exponent = _parseUnary(); // Right-associative: 2^3^2 = 512
      final result = math.pow(base, exponent).toDouble();
      if (result.isNaN) {
        throw const MathEvaluationException('Invalid power operation');
      }
      return result;
    }
    return base;
  }

  double _parsePostfix() {
    var value = _parsePrimary();
    while (_current?.type == _TokenType.operator &&
        (_current!.value == '!' || _current!.value == '%')) {
      final op = _current!.value;
      _pos++;
      if (op == '!') {
        value = _factorial(value);
      } else {
        value = value / 100.0;
      }
    }
    return value;
  }

  double _parsePrimary() {
    final tok = _current;
    if (tok == null) {
      throw const MathEvaluationException('Unexpected end of expression');
    }

    if (tok.type == _TokenType.number) {
      _pos++;
      return double.parse(tok.value);
    }

    if (tok.type == _TokenType.lparen) {
      _pos++;
      final val = _parseAddSub();
      if (_current?.type != _TokenType.rparen) {
        throw const MathEvaluationException('Missing closing parenthesis ")"');
      }
      _pos++;
      return val;
    }

    if (tok.type == _TokenType.identifier) {
      _pos++;
      final name = tok.value;

      // Constants
      switch (name) {
        case 'pi':
        case 'π':
          return math.pi;
        case 'e':
          return math.e;
        case 'phi':
        case 'φ':
          return (1 + math.sqrt(5)) / 2;
        case 'ans':
          return ans;
        case 'm':
          return memory;
      }

      // Allow √9 without mandatory parentheses
      if (name == '√' && _current?.type != _TokenType.lparen) {
        final arg = _parseUnary();
        if (arg < 0) {
          throw const MathEvaluationException('Square root of negative number');
        }
        return math.sqrt(arg);
      }

      // Function call
      if (_current?.type != _TokenType.lparen) {
        throw MathEvaluationException('Expected "(" after function "$name"');
      }
      _pos++; // consume '('

      final args = <double>[];
      if (_current?.type != _TokenType.rparen) {
        args.add(_parseAddSub());
        while (_current?.type == _TokenType.comma) {
          _pos++;
          args.add(_parseAddSub());
        }
      }

      if (_current?.type != _TokenType.rparen) {
        throw MathEvaluationException('Missing ")" in $name(...)');
      }
      _pos++; // consume ')'

      return _evalFunction(name, args);
    }

    throw MathEvaluationException('Unexpected token "${tok.value}"');
  }

  double _toRadians(double angle) {
    switch (angleUnit) {
      case AngleUnit.deg:
        return angle * math.pi / 180.0;
      case AngleUnit.rad:
        return angle;
      case AngleUnit.grad:
        return angle * math.pi / 200.0;
    }
  }

  double _fromRadians(double radians) {
    switch (angleUnit) {
      case AngleUnit.deg:
        return radians * 180.0 / math.pi;
      case AngleUnit.rad:
        return radians;
      case AngleUnit.grad:
        return radians * 200.0 / math.pi;
    }
  }

  double _evalFunction(String name, List<double> args) {
    void requireArgs(int count) {
      if (args.length != count) {
        throw MathEvaluationException(
          'Function "$name" expects $count argument(s), got ${args.length}',
        );
      }
    }

    switch (name) {
      case 'sin':
        requireArgs(1);
        return math.sin(_toRadians(args[0]));
      case 'cos':
        requireArgs(1);
        return math.cos(_toRadians(args[0]));
      case 'tan':
        requireArgs(1);
        final rad = _toRadians(args[0]);
        final c = math.cos(rad);
        if (c.abs() < 1e-15) {
          throw const MathEvaluationException('tan is undefined at this angle');
        }
        return math.tan(rad);
      case 'csc':
        requireArgs(1);
        final s = math.sin(_toRadians(args[0]));
        if (s.abs() < 1e-15) {
          throw const MathEvaluationException('csc is undefined at this angle');
        }
        return 1 / s;
      case 'sec':
        requireArgs(1);
        final c = math.cos(_toRadians(args[0]));
        if (c.abs() < 1e-15) {
          throw const MathEvaluationException('sec is undefined at this angle');
        }
        return 1 / c;
      case 'cot':
        requireArgs(1);
        final t = math.tan(_toRadians(args[0]));
        if (t.abs() < 1e-15) {
          throw const MathEvaluationException('cot is undefined at this angle');
        }
        return 1 / t;
      case 'asin':
        requireArgs(1);
        if (args[0] < -1 || args[0] > 1) {
          throw const MathEvaluationException('asin domain is [-1, 1]');
        }
        return _fromRadians(math.asin(args[0]));
      case 'acos':
        requireArgs(1);
        if (args[0] < -1 || args[0] > 1) {
          throw const MathEvaluationException('acos domain is [-1, 1]');
        }
        return _fromRadians(math.acos(args[0]));
      case 'atan':
        requireArgs(1);
        return _fromRadians(math.atan(args[0]));

      // Hyperbolic
      case 'sinh':
        requireArgs(1);
        return (math.exp(args[0]) - math.exp(-args[0])) / 2;
      case 'cosh':
        requireArgs(1);
        return (math.exp(args[0]) + math.exp(-args[0])) / 2;
      case 'tanh':
        requireArgs(1);
        final ePos = math.exp(args[0]);
        final eNeg = math.exp(-args[0]);
        return (ePos - eNeg) / (ePos + eNeg);
      case 'asinh':
        requireArgs(1);
        final x = args[0];
        return math.log(x + math.sqrt(x * x + 1));
      case 'acosh':
        requireArgs(1);
        if (args[0] < 1) {
          throw const MathEvaluationException('acosh domain is x >= 1');
        }
        final x = args[0];
        return math.log(x + math.sqrt(x * x - 1));
      case 'atanh':
        requireArgs(1);
        if (args[0] <= -1 || args[0] >= 1) {
          throw const MathEvaluationException('atanh domain is (-1, 1)');
        }
        return 0.5 * math.log((1 + args[0]) / (1 - args[0]));

      // Logarithms & Exponents
      case 'ln':
        requireArgs(1);
        if (args[0] <= 0) {
          throw const MathEvaluationException('ln domain is x > 0');
        }
        return math.log(args[0]);
      case 'log':
        requireArgs(1);
        if (args[0] <= 0) {
          throw const MathEvaluationException('log domain is x > 0');
        }
        return math.log(args[0]) / math.ln10;
      case 'log2':
        requireArgs(1);
        if (args[0] <= 0) {
          throw const MathEvaluationException('log2 domain is x > 0');
        }
        return math.log(args[0]) / math.ln2;
      case 'logbase':
        requireArgs(2);
        if (args[0] <= 0 || args[0] == 1 || args[1] <= 0) {
          throw const MathEvaluationException('Invalid base or argument for logBase');
        }
        return math.log(args[1]) / math.log(args[0]);
      case 'exp':
        requireArgs(1);
        return math.exp(args[0]);

      // Roots & Rounding
      case 'sqrt':
      case '√':
        requireArgs(1);
        if (args[0] < 0) {
          throw const MathEvaluationException('Square root of negative number');
        }
        return math.sqrt(args[0]);
      case 'cbrt':
        requireArgs(1);
        return args[0] < 0
            ? -math.pow(-args[0], 1 / 3).toDouble()
            : math.pow(args[0], 1 / 3).toDouble();
      case 'root':
        requireArgs(2); // root(n, x)
        if (args[0] == 0) {
          throw const MathEvaluationException('0th root is undefined');
        }
        return math.pow(args[1], 1 / args[0]).toDouble();
      case 'abs':
        requireArgs(1);
        return args[0].abs();
      case 'floor':
        requireArgs(1);
        return args[0].floorToDouble();
      case 'ceil':
        requireArgs(1);
        return args[0].ceilToDouble();
      case 'round':
        if (args.length == 1) return args[0].roundToDouble();
        if (args.length == 2) {
          final places = args[1].round();
          if (args[1] != places.toDouble() || places < 0 || places > 10) {
            throw const MathEvaluationException('round decimal places must be an integer from 0 to 10');
          }
          final factor = math.pow(10, places).toDouble();
          return (args[0] * factor).roundToDouble() / factor;
        }
        throw MathEvaluationException('Function "round" expects 1 or 2 arguments, got ${args.length}');

      // Combinatorics & Number Theory
      case 'ncr':
        requireArgs(2);
        return _nCr(args[0], args[1]);
      case 'npr':
        requireArgs(2);
        return _nPr(args[0], args[1]);
      case 'gcd':
        requireArgs(2);
        return _gcd(args[0].round(), args[1].round()).toDouble();
      case 'lcm':
        requireArgs(2);
        final a = args[0].round().abs();
        final b = args[1].round().abs();
        if (a == 0 || b == 0) return 0;
        return ((a * b) ~/ _gcd(a, b)).toDouble();

      default:
        throw MathEvaluationException('Unknown function "$name"');
    }
  }

  double _factorial(double n) {
    if (n < 0 || (n - n.roundToDouble()).abs() > 1e-9) {
      throw const MathEvaluationException(
        'Factorial requires a non-negative integer',
      );
    }
    final intVal = n.round();
    if (intVal > 170) {
      throw const MathEvaluationException('Factorial overflow (max 170!)');
    }
    var res = 1.0;
    for (var i = 2; i <= intVal; i++) {
      res *= i;
    }
    return res;
  }

  double _nPr(double nVal, double rVal) {
    final n = nVal.round();
    final r = rVal.round();
    if (n < 0 || r < 0 || r > n) {
      throw const MathEvaluationException('nPr requires 0 <= r <= n');
    }
    var res = 1.0;
    for (var i = 0; i < r; i++) {
      res *= (n - i);
    }
    return res;
  }

  double _nCr(double nVal, double rVal) {
    final n = nVal.round();
    final r = rVal.round();
    if (n < 0 || r < 0 || r > n) {
      throw const MathEvaluationException('nCr requires 0 <= r <= n');
    }
    final k = math.min(r, n - r);
    var res = 1.0;
    for (var i = 1; i <= k; i++) {
      res = res * (n - k + i) / i;
    }
    return res.roundToDouble();
  }

  int _gcd(int a, int b) {
    var x = a.abs();
    var y = b.abs();
    while (y != 0) {
      final t = y;
      y = x % y;
      x = t;
    }
    return x;
  }
}
