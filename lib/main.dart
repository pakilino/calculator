import 'package:flutter/material.dart';

void main() => runApp(const CalculatorApp());

class CalculatorApp extends StatelessWidget {
  const CalculatorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Calculator',
        theme: ThemeData.dark(useMaterial3: true),
        home: const CalculatorScreen(),
      );
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String number1 = '';
  String number2 = '';
  String? operation;
  bool resultShown = false;

  static const background = Color(0xFF161616);
  static const darkGray = Color(0xFF2E2E2E);
  static const lightGray = Color(0xFF818181);
  static const orange = Color(0xFFFF9800);

  String get displayText => '${number1.isEmpty ? '0' : number1}'
      '${operation == null ? '' : ' $operation '}$number2';

  void pressDigit(String digit) {
    setState(() {
      if (operation == null) {
        number1 = '${resultShown ? '' : number1}$digit';
        resultShown = false;
      } else {
        number2 += digit;
        resultShown = false;
      }
    });
  }

  void pressDecimal() {
    setState(() {
      if (operation == null) {
        final base = resultShown ? '' : number1;
        if (base.contains('.')) return;
        number1 = base.isEmpty ? '0.' : '$base.';
        resultShown = false;
      } else {
        if (number2.contains('.')) return;
        number2 = number2.isEmpty ? '0.' : '$number2.';
        resultShown = false;
      }
    });
  }

  void chooseOperation(String value) {
    if (number1.isEmpty) return;
    setState(() {
      operation = value;
      number2 = '';
      resultShown = false;
    });
  }

  void delete() {
    setState(() {
      if (number2.isNotEmpty) {
        number2 = number2.substring(0, number2.length - 1);
      } else if (operation != null) {
        operation = null;
      } else if (number1.isNotEmpty) {
        number1 = number1.substring(0, number1.length - 1);
        resultShown = false;
      }
    });
  }

  void calculate() {
    final a = double.tryParse(number1);
    final b = double.tryParse(number2);
    if (a == null || b == null || operation == null ||
        (operation == '÷' && b == 0)) return;
    final value = switch (operation) {
      '+' => a + b,
      '-' => a - b,
      '×' => a * b,
      '÷' => a / b,
      _ => double.nan,
    };
    final formatted = !value.isFinite
        ? 'Error'
        : value == value.toIntToDouble()
            ? value.toInt().toString()
            : value.toString();
    setState(() {
      number1 = formatted;
      number2 = '';
      operation = null;
      resultShown = true;
    });
  }

  void clear() => setState(() {
        number1 = '';
        number2 = '';
        operation = null;
        resultShown = false;
      });

  Widget calcButton(String label, {Color color = darkGray,
      Color textColor = Colors.white, int flex = 1, VoidCallback? onTap}) =>
      Expanded(
        flex: flex,
        child: AspectRatio(
          aspectRatio: flex == 2 ? 2 : 1,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Material(
              color: color,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: Center(
                  child: Text(label, style: TextStyle(
                    color: textColor, fontSize: 28, fontWeight: FontWeight.w500)),
                ),
              ),
            ),
          ),
        ),
      );

  Widget buttonRow(List<Widget> children) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              children: [
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(displayText,
                      maxLines: 1,
                      style: const TextStyle(color: Colors.white,
                        fontSize: 64, fontWeight: FontWeight.w300)),
                  ),
                ),
                const SizedBox(height: 24),
                buttonRow([
                  calcButton('AC', color: lightGray, textColor: Colors.black,
                    flex: 2, onTap: clear),
                  calcButton('DEL', color: lightGray, textColor: Colors.black,
                    onTap: delete),
                  calcButton('÷', color: orange,
                    onTap: () => chooseOperation('÷')),
                ]),
                for (final row in [
                  ['7', '8', '9', '×'],
                  ['4', '5', '6', '-'],
                  ['1', '2', '3', '+'],
                ])
                  buttonRow(row.map((symbol) {
                    final isOperator = ['×', '-', '+'].contains(symbol);
                    return calcButton(symbol,
                      color: isOperator ? orange : darkGray,
                      onTap: () => isOperator
                          ? chooseOperation(symbol)
                          : pressDigit(symbol));
                  }).toList()),
                buttonRow([
                  calcButton('0', flex: 2, onTap: () => pressDigit('0')),
                  calcButton('.', onTap: pressDecimal),
                  calcButton('=', color: orange, onTap: calculate),
                ]),
              ],
            ),
          ),
        ),
      );
}

extension on double {
  double toIntToDouble() => toInt().toDouble();
}
