import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/scientific_math_engine.dart';

class GraphPlotScreen extends StatefulWidget {
  const GraphPlotScreen({super.key});

  @override
  State<GraphPlotScreen> createState() => _GraphPlotScreenState();
}

class _GraphPlotScreenState extends State<GraphPlotScreen> {
  final TextEditingController _equationController =
      TextEditingController(text: 'y = x^2');
  String? _error;
  String _plottedExpression = 'x^2';

  @override
  void dispose() {
    _equationController.dispose();
    super.dispose();
  }

  String _extractExpression(String input) {
    var expression = input.trim();
    expression = expression.replaceFirst(
      RegExp(r'^(?:y|f\s*\(\s*x\s*\))\s*=\s*', caseSensitive: false),
      '',
    );
    if (expression.isEmpty) {
      throw const FormatException('Enter an equation, for example y = x^2.');
    }
    if (!RegExp(r'\bx\b', caseSensitive: false).hasMatch(expression)) {
      throw const FormatException('The equation must contain the variable x.');
    }
    return expression;
  }

  void _plot() {
    try {
      final expression = _extractExpression(_equationController.text);
      // Validate the expression at x = 1 before drawing the curve.
      final testExpression =
          expression.replaceAll(RegExp(r'\bx\b', caseSensitive: false), '(1)');
      ScientificMathEngine().evaluate(testExpression, angleUnit: AngleUnit.rad);
      setState(() {
        _plottedExpression = expression;
        _error = null;
      });
    } catch (e) {
      setState(() {
        _error = e is FormatException
            ? e.message.toString()
            : 'Could not understand this equation. Check the expression and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Graph Plotter'),
        backgroundColor: const Color(0xFF0B0E14),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Enter a function of x',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _equationController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _plot(),
                      decoration: InputDecoration(
                        hintText: 'e.g. y = x^2',
                        filled: true,
                        fillColor: const Color(0xFF171C28),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _plot,
                    child: const Text('Plot'),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFFF8585)),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'y = $_plottedExpression',
                style: const TextStyle(
                  color: Color(0xFF93C5FD),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF10141E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: CustomPaint(
                    painter: _FunctionGraphPainter(_plottedExpression),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Showing x from -10 to 10. Use x, powers (^), brackets, and supported calculator functions.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FunctionGraphPainter extends CustomPainter {
  final String expression;
  static const double xMin = -10;
  static const double xMax = 10;
  static const int sampleCount = 800;

  _FunctionGraphPainter(this.expression);

  List<Offset?> _sampleValues() {
    final engine = ScientificMathEngine();
    final values = <Offset?>[];
    for (var i = 0; i <= sampleCount; i++) {
      final x = xMin + (xMax - xMin) * i / sampleCount;
      final xLiteral = x.toStringAsPrecision(12);
      final replaced = expression.replaceAll(
        RegExp(r'\bx\b', caseSensitive: false),
        '($xLiteral)',
      );
      try {
        final y = engine.evaluate(replaced, angleUnit: AngleUnit.rad);
        values.add(y.isFinite && y.abs() < 1e8 ? Offset(x, y) : null);
      } catch (_) {
        values.add(null);
      }
    }
    return values;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 42.0;
    const right = 12.0;
    const top = 16.0;
    const bottom = 32.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      math.max(left + 1, size.width - right),
      math.max(top + 1, size.height - bottom),
    );

    final samples = _sampleValues();
    final finiteY = samples.whereType<Offset>().map((p) => p.dy).toList();
    if (finiteY.isEmpty) return;

    var yMin = math.min(0.0, finiteY.reduce(math.min));
    var yMax = math.max(0.0, finiteY.reduce(math.max));
    if ((yMax - yMin).abs() < 1e-9) {
      yMin -= 1;
      yMax += 1;
    }
    final padding = (yMax - yMin) * 0.08;
    yMin -= padding;
    yMax += padding;

    double px(double x) => plot.left + (x - xMin) / (xMax - xMin) * plot.width;
    double py(double y) => plot.bottom - (y - yMin) / (yMax - yMin) * plot.height;

    final gridPaint = Paint()
      ..color = Colors.white.withAlpha(22)
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = Colors.white.withAlpha(150)
      ..strokeWidth = 1.4;

    for (var x = -10; x <= 10; x += 1) {
      final xPos = px(x.toDouble());
      canvas.drawLine(Offset(xPos, plot.top), Offset(xPos, plot.bottom),
          x == 0 ? axisPaint : gridPaint);
      if (x % 2 == 0) {
        _drawLabel(canvas, '$x', Offset(xPos, plot.bottom + 5),
            align: TextAlign.center);
      }
    }

    final yStep = _niceStep(yMax - yMin);
    var yTick = (yMin / yStep).ceil() * yStep;
    while (yTick <= yMax && yStep > 0) {
      final yPos = py(yTick);
      canvas.drawLine(Offset(plot.left, yPos), Offset(plot.right, yPos),
          yTick.abs() < 1e-9 ? axisPaint : gridPaint);
      if (yTick.abs() > 1e-9) {
        _drawLabel(canvas, _formatTick(yTick), Offset(plot.left - 7, yPos - 7),
            align: TextAlign.right);
      }
      yTick += yStep;
    }

    final curvePaint = Paint()
      ..color = const Color(0xFF60A5FA)
      ..strokeWidth = 2.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    var drawing = false;
    for (final point in samples) {
      if (point == null) {
        drawing = false;
        continue;
      }
      final screenPoint = Offset(px(point.dx), py(point.dy));
      if (!screenPoint.dy.isFinite ||
          screenPoint.dy < plot.top - plot.height ||
          screenPoint.dy > plot.bottom + plot.height) {
        drawing = false;
        continue;
      }
      if (!drawing) {
        path.moveTo(screenPoint.dx, screenPoint.dy);
        drawing = true;
      } else {
        path.lineTo(screenPoint.dx, screenPoint.dy);
      }
    }
    canvas.save();
    canvas.clipRect(plot);
    canvas.drawPath(path, curvePaint);
    canvas.restore();

    _drawLabel(canvas, 'x', Offset(plot.right - 5, plot.bottom + 5),
        align: TextAlign.right);
    _drawLabel(canvas, 'y', Offset(plot.left + 5, plot.top),
        align: TextAlign.left);
  }

  double _niceStep(double span) {
    if (!span.isFinite || span <= 0) return 1;
    final raw = span / 6;
    final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final fraction = raw / power;
    final nice = fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 5 ? 5 : 10;
    return nice * power;
  }

  String _formatTick(double value) =>
      value.abs() >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

  void _drawLabel(Canvas canvas, String text, Offset position,
      {TextAlign align = TextAlign.left}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.white54, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout();
    final offset = align == TextAlign.right
        ? Offset(position.dx - painter.width, position.dy)
        : align == TextAlign.center
            ? Offset(position.dx - painter.width / 2, position.dy)
            : position;
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _FunctionGraphPainter oldDelegate) =>
      oldDelegate.expression != expression;
}
