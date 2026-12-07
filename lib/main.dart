import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'engine/scientific_math_engine.dart';
import 'services/gemini_ai_service.dart';

void main() {
  runApp(const AiScientificCalculatorApp());
}

class AiScientificCalculatorApp extends StatelessWidget {
  const AiScientificCalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Scientific Calculator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F8EF7),
          brightness: Brightness.dark,
          surface: const Color(0xFF10131A),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B0E14),
      ),
      home: const CalculatorHomePage(),
    );
  }
}

class CalculationHistoryItem {
  final String expression;
  final String result;
  final DateTime timestamp;

  CalculationHistoryItem({
    required this.expression,
    required this.result,
    required this.timestamp,
  });
}

class _AiChatMessage {
  final bool isUser;
  final String text;
  final AiMathResponse? structured;
  final bool isError;

  _AiChatMessage({
    required this.isUser,
    required this.text,
    this.structured,
    this.isError = false,
  });
}

class CalculatorHomePage extends StatefulWidget {
  const CalculatorHomePage({super.key});

  @override
  State<CalculatorHomePage> createState() => _CalculatorHomePageState();
}

class _CalculatorHomePageState extends State<CalculatorHomePage> {
  final ScientificMathEngine _engine = ScientificMathEngine();
  final TextEditingController _aiPromptController = TextEditingController();
  final ScrollController _aiScrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  String _apiKey = '';
  Uint8List? _pendingImageBytes;
  String? _pendingImageName;
  String? _pendingImageMimeType;
  String _expression = '';
  String _result = '0';
  String _livePreview = '';
  String? _errorText;

  AngleUnit _angleUnit = AngleUnit.deg;
  bool _secondMode = false;
  bool _hyperbolicMode = false;
  bool _showAiPanel = false;
  bool _aiLoading = false;

  double _ans = 0.0;
  double _memory = 0.0;
  bool _hasMemory = false;

  final List<CalculationHistoryItem> _history = [];
  final List<_AiChatMessage> _aiMessages = [];

  @override
  void dispose() {
    _aiPromptController.dispose();
    _aiScrollController.dispose();
    super.dispose();
  }

  void _updateLivePreview() {
    if (_expression.trim().isEmpty) {
      _livePreview = '';
      _errorText = null;
      return;
    }

    try {
      final val = _engine.evaluate(
        _expression,
        angleUnit: _angleUnit,
        ans: _ans,
        memory: _memory,
      );
      _livePreview = '= ${ScientificMathEngine.formatNumber(val)}';
      _errorText = null;
    } catch (_) {
      _livePreview = '';
    }
  }

  void _appendToken(String token) {
    setState(() {
      _errorText = null;
      _expression += token;
      _updateLivePreview();
    });
  }

  void _backspace() {
    if (_expression.isEmpty) return;
    setState(() {
      _errorText = null;
      // Remove multi-character function prefixes cleanly when possible
      const suffixes = [
        'asinh(',
        'acosh(',
        'atanh(',
        'sinh(',
        'cosh(',
        'tanh(',
        'asin(',
        'acos(',
        'atan(',
        'sqrt(',
        'cbrt(',
        'log2(',
        'sin(',
        'cos(',
        'tan(',
        'log(',
        'ln(',
        'abs(',
        'nCr(',
        'nPr(',
        'Ans',
        'mod',
      ];
      var removed = false;
      for (final s in suffixes) {
        if (_expression.endsWith(s)) {
          _expression = _expression.substring(0, _expression.length - s.length);
          removed = true;
          break;
        }
      }
      if (!removed) {
        _expression = _expression.substring(0, _expression.length - 1);
      }
      _updateLivePreview();
    });
  }

  void _clearAll() {
    setState(() {
      _expression = '';
      _result = '0';
      _livePreview = '';
      _errorText = null;
    });
  }

  void _evaluate() {
    if (_expression.trim().isEmpty) return;
    try {
      final val = _engine.evaluate(
        _expression,
        angleUnit: _angleUnit,
        ans: _ans,
        memory: _memory,
      );
      final formatted = ScientificMathEngine.formatNumber(val);
      setState(() {
        _ans = val;
        _result = formatted;
        _livePreview = '';
        _errorText = null;
        _history.insert(
          0,
          CalculationHistoryItem(
            expression: _expression,
            result: formatted,
            timestamp: DateTime.now(),
          ),
        );
      });
    } on MathEvaluationException catch (e) {
      setState(() {
        _errorText = e.message;
      });
    }
  }

  void _cycleAngleUnit() {
    setState(() {
      _angleUnit = AngleUnit.values[(_angleUnit.index + 1) % 3];
      _updateLivePreview();
    });
  }

  void _memoryAction(String action) {
    final currentVal = double.tryParse(_result) ?? _ans;
    setState(() {
      switch (action) {
        case 'MC':
          _memory = 0.0;
          _hasMemory = false;
          break;
        case 'MR':
          _expression += ScientificMathEngine.formatNumber(_memory);
          _updateLivePreview();
          break;
        case 'M+':
          _memory += currentVal;
          _hasMemory = true;
          break;
        case 'M-':
          _memory -= currentVal;
          _hasMemory = true;
          break;
      }
    });
  }

  Future<void> _sendAiPrompt([String? presetPrompt]) async {
    final typedPrompt = (presetPrompt ?? _aiPromptController.text).trim();
    final imageBytes = _pendingImageBytes;
    if ((typedPrompt.isEmpty && imageBytes == null) || _aiLoading) return;

    final prompt = typedPrompt.isEmpty
        ? 'Please read the attached question, solve it, and explain the answer step by step.'
        : typedPrompt;

    if (presetPrompt == null) {
      _aiPromptController.clear();
    }

    setState(() {
      _showAiPanel = true;
      _aiLoading = true;
      _aiMessages.add(_AiChatMessage(
        isUser: true,
        text: imageBytes == null
            ? prompt
            : '$prompt\\n[Attached image: ${_pendingImageName ?? 'question image'}]',
      ));
    });
    _scrollAiToBottom();

    try {
      final ai = GeminiAiService(apiKey: _apiKey);
      final response = await ai.solveOrExplain(
        prompt: prompt,
        currentExpression: _expression,
        currentResult: _result,
        angleUnit: _angleUnit,
        imageBytes: imageBytes,
        imageMimeType: _pendingImageMimeType ?? 'image/jpeg',
      );

      if (!mounted) return;
      setState(() {
        _aiMessages.add(_AiChatMessage(
          isUser: false,
          text: response.summary,
          structured: response,
        ));
        if (imageBytes != null) {
          _pendingImageBytes = null;
          _pendingImageName = null;
          _pendingImageMimeType = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiMessages.add(_AiChatMessage(
          isUser: false,
          text: e.toString(),
          isError: true,
        ));
      });
    } finally {
      if (mounted) {
        setState(() => _aiLoading = false);
        _scrollAiToBottom();
      }
    }
  }

  Future<void> _pickQuestionImage(ImageSource source) async {
    try {
      final file = await _imagePicker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 2400,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      final extension = file.name.toLowerCase().split('.').last;
      final mimeType = extension == 'png'
          ? 'image/png'
          : extension == 'webp'
              ? 'image/webp'
              : 'image/jpeg';

      if (!mounted) return;
      setState(() {
        _pendingImageBytes = bytes;
        _pendingImageName = file.name;
        _pendingImageMimeType = mimeType;
        _showAiPanel = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open image: $e')),
      );
    }
  }

  void _scrollAiToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_aiScrollController.hasClients) {
        _aiScrollController.animateTo(
          _aiScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _loadAiExpression(String expr) {
    setState(() {
      _expression = expr;
      _showAiPanel = false;
    });
    _evaluate();
  }

  Future<void> _showApiKeyDialog() async {
    final controller = TextEditingController(text: _apiKey);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gemini API Key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a Gemini API key for this session. The key is not bundled in the APK or saved permanently. Free-tier limits apply, and Google may use free-tier content to improve its products. Avoid sending private information.',
              style: TextStyle(fontSize: 13, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'AIza...',
                labelText: 'Gemini API Key',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Use key'),
          ),
        ],
      ),
    );

    if (updated != null) {
      setState(() => _apiKey = updated);
    }
    controller.dispose();
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF151923),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Calculation History',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  if (_history.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setState(() => _history.clear());
                        Navigator.pop(ctx);
                      },
                      child: const Text('Clear'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _history.isEmpty
                    ? const Center(
                        child: Text(
                          'No calculations yet.',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _history.length,
                        separatorBuilder: (_, __) =>
                            const Divider(color: Colors.white12),
                        itemBuilder: (_, index) {
                          final item = _history[index];
                          return ListTile(
                            title: Text(
                              item.expression,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            subtitle: Text(
                              '= ${item.result}',
                              style: const TextStyle(
                                color: Color(0xFF7FB3FF),
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            onTap: () {
                              setState(() {
                                _expression = item.expression;
                                _result = item.result;
                                _updateLivePreview();
                              });
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0E14),
        elevation: 0,
        titleSpacing: 12,
        title: Row(
          children: [
            _TopBadgeButton(
              label: _angleUnit.name.toUpperCase(),
              active: true,
              onTap: _cycleAngleUnit,
            ),
            const SizedBox(width: 8),
            if (_hasMemory)
              const _TopBadgeButton(
                label: 'M',
                active: true,
                color: Color(0xFF34D399),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'History',
            onPressed: _showHistorySheet,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Gemini API Key',
            onPressed: _showApiKeyDialog,
            icon: Icon(
              Icons.key,
              color: _apiKey.trim().isEmpty ? Colors.amber : Colors.greenAccent,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.tonalIcon(
              onPressed: () => setState(() => _showAiPanel = !_showAiPanel),
              icon: Icon(
                _showAiPanel ? Icons.calculate_outlined : Icons.auto_awesome,
                size: 18,
              ),
              label: Text(_showAiPanel ? 'Keypad' : 'AI Math'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildDisplay(),
            const Divider(height: 1, color: Colors.white12),
            Expanded(
              child: _showAiPanel ? _buildAiPanel() : _buildKeypad(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDisplay() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      color: const Color(0xFF10141E),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: SelectableText(
              _expression.isEmpty ? '0' : _expression,
              style: TextStyle(
                fontSize: 22,
                color: _expression.isEmpty ? Colors.white38 : Colors.white70,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Copy result',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy, size: 18, color: Colors.white54),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _result));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied result to clipboard'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                  if (_errorText != null)
                    TextButton.icon(
                      onPressed: () => _sendAiPrompt(
                        'Why did "$_expression" fail with error "$_errorText", and how can I fix it?',
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 15),
                      label: const Text('Ask AI'),
                    )
                  else if (_expression.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _sendAiPrompt(
                        'Explain step-by-step how to evaluate: $_expression',
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 15),
                      label: const Text('Explain'),
                    ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: SelectableText(
                    _errorText ?? _result,
                    style: TextStyle(
                      fontSize: _errorText != null ? 16 : 36,
                      fontWeight: FontWeight.w600,
                      color: _errorText != null
                          ? const Color(0xFFFF6B6B)
                          : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_livePreview.isNotEmpty && _errorText == null)
            Text(
              _livePreview,
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFF7FB3FF),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKeypad() {
    final trigSin = _hyperbolicMode
        ? (_secondMode ? 'asinh(' : 'sinh(')
        : (_secondMode ? 'asin(' : 'sin(');
    final trigCos = _hyperbolicMode
        ? (_secondMode ? 'acosh(' : 'cosh(')
        : (_secondMode ? 'acos(' : 'cos(');
    final trigTan = _hyperbolicMode
        ? (_secondMode ? 'atanh(' : 'tanh(')
        : (_secondMode ? 'atan(' : 'tan(');

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          // Memory & Mode Strip
          Row(
            children: [
              _miniKey('MC', onTap: () => _memoryAction('MC')),
              _miniKey('MR', onTap: () => _memoryAction('MR')),
              _miniKey('M+', onTap: () => _memoryAction('M+')),
              _miniKey('M-', onTap: () => _memoryAction('M-')),
              _miniKey(
                '2nd',
                active: _secondMode,
                onTap: () => setState(() => _secondMode = !_secondMode),
              ),
              _miniKey(
                'HYP',
                active: _hyperbolicMode,
                onTap: () => setState(() => _hyperbolicMode = !_hyperbolicMode),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Scientific Function Rows
          _buttonRow([
            _sciBtn(trigSin.replaceAll('(', ''), () => _appendToken(trigSin)),
            _sciBtn(trigCos.replaceAll('(', ''), () => _appendToken(trigCos)),
            _sciBtn(trigTan.replaceAll('(', ''), () => _appendToken(trigTan)),
            _sciBtn(_secondMode ? '10^x' : 'log',
                () => _appendToken(_secondMode ? '10^' : 'log(')),
            _sciBtn(_secondMode ? 'e^x' : 'ln',
                () => _appendToken(_secondMode ? 'exp(' : 'ln(')),
          ]),
          _buttonRow([
            _sciBtn(_secondMode ? 'x³' : 'x²',
                () => _appendToken(_secondMode ? '^3' : '^2')),
            _sciBtn(_secondMode ? '∛x' : '√x',
                () => _appendToken(_secondMode ? 'cbrt(' : 'sqrt(')),
            _sciBtn(_secondMode ? 'nPr' : 'nCr',
                () => _appendToken(_secondMode ? 'nPr(' : 'nCr(')),
            _sciBtn('x^y', () => _appendToken('^')),
            _sciBtn('n!', () => _appendToken('!')),
          ]),
          _buttonRow([
            _sciBtn('(', () => _appendToken('(')),
            _sciBtn(')', () => _appendToken(')')),
            _sciBtn(',', () => _appendToken(',')),
            _sciBtn('π', () => _appendToken('π')),
            _sciBtn(_secondMode ? 'φ' : 'e',
                () => _appendToken(_secondMode ? 'φ' : 'e')),
          ]),
          // Standard Numeric & Operator Pad
          _buttonRow([
            _actionBtn('AC', _clearAll, color: const Color(0xFF7F1D1D)),
            _actionBtn('⌫', _backspace, color: const Color(0xFF283144)),
            _actionBtn('%', () => _appendToken('%'),
                color: const Color(0xFF283144)),
            _actionBtn('mod', () => _appendToken(' mod '),
                color: const Color(0xFF283144)),
            _opBtn('÷', () => _appendToken('/')),
          ]),
          _buttonRow([
            _numBtn('7', () => _appendToken('7')),
            _numBtn('8', () => _appendToken('8')),
            _numBtn('9', () => _appendToken('9')),
            _sciBtn('abs', () => _appendToken('abs(')),
            _opBtn('×', () => _appendToken('*')),
          ]),
          _buttonRow([
            _numBtn('4', () => _appendToken('4')),
            _numBtn('5', () => _appendToken('5')),
            _numBtn('6', () => _appendToken('6')),
            _sciBtn('log₂', () => _appendToken('log2(')),
            _opBtn('−', () => _appendToken('-')),
          ]),
          _buttonRow([
            _numBtn('1', () => _appendToken('1')),
            _numBtn('2', () => _appendToken('2')),
            _numBtn('3', () => _appendToken('3')),
            _sciBtn('Ans', () => _appendToken('Ans')),
            _opBtn('+', () => _appendToken('+')),
          ]),
          _buttonRow([
            _numBtn('0', () => _appendToken('0'), flex: 2),
            _numBtn('.', () => _appendToken('.')),
            _sciBtn('1/x', () => _appendToken('1/(')),
            _actionBtn('=', _evaluate, color: const Color(0xFF2563EB)),
          ]),
        ],
      ),
    );
  }

  Widget _buildAiPanel() {
    return Column(
      children: [
        // Quick Action Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _aiChip('Explain current', () {
                final expr = _expression.isEmpty ? _result : _expression;
                _sendAiPrompt('Explain step-by-step: $expr');
              }),
              _aiChip('Compound interest', () {
                _sendAiPrompt(
                  'Calculate compound interest on \$5000 at 6.5% compounded monthly for 8 years',
                );
              }),
              _aiChip('Projectile range', () {
                _sendAiPrompt(
                  'Find the horizontal range of a projectile launched at 45 m/s at 35 degrees (g = 9.81 m/s^2)',
                );
              }),
              _aiChip('Quadratic roots', () {
                _sendAiPrompt('Solve 2x^2 - 7x + 3 = 0 step by step');
              }),
            ],
          ),
        ),
        Expanded(
          child: _aiMessages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _apiKey.trim().isEmpty
                          ? 'Tap the key icon above to enter a Gemini API key. You can type a question or attach a photo of a worksheet for step-by-step help.'
                          : 'Ask a question or attach a photo of a printed or handwritten problem. AI-generated formulas can be loaded directly into the calculator.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, height: 1.4),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _aiScrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _aiMessages.length,
                  itemBuilder: (_, idx) {
                    final msg = _aiMessages[idx];
                    return _buildAiBubble(msg);
                  },
                ),
        ),
        if (_aiLoading)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (_pendingImageBytes != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF171C28),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _pendingImageBytes!,
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _pendingImageName ?? 'Question image attached',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove image',
                    onPressed: _aiLoading
                        ? null
                        : () => setState(() {
                              _pendingImageBytes = null;
                              _pendingImageName = null;
                              _pendingImageMimeType = null;
                            }),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 12),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Choose question image',
                onPressed: _aiLoading ? null : () => _pickQuestionImage(ImageSource.gallery),
                icon: const Icon(Icons.image_outlined, color: Color(0xFF93C5FD)),
              ),
              IconButton(
                tooltip: 'Take a photo',
                onPressed: _aiLoading ? null : () => _pickQuestionImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, color: Color(0xFF93C5FD)),
              ),
              Expanded(
                child: TextField(
                  controller: _aiPromptController,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendAiPrompt(),
                  decoration: InputDecoration(
                    hintText: 'Ask a question or attach a photo...',
                    filled: true,
                    fillColor: const Color(0xFF171C28),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _aiLoading ? null : () => _sendAiPrompt(),
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAiBubble(_AiChatMessage msg) {
    final bg = msg.isUser
        ? const Color(0xFF1D4ED8)
        : msg.isError
            ? const Color(0xFF4C1D24)
            : const Color(0xFF171C28);

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              msg.text,
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            if (msg.structured != null && msg.structured!.steps.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...msg.structured!.steps.asMap().entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${e.key + 1}. ${e.value}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
            ],
            if (msg.structured?.answerNote != null &&
                msg.structured!.answerNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Note: ${msg.structured!.answerNote}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF93C5FD),
                ),
              ),
            ],
            if (msg.structured?.executableExpression != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E131D),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        msg.structured!.executableExpression!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: Color(0xFF6EE7B7),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () => _loadAiExpression(
                        msg.structured!.executableExpression!,
                      ),
                      child: const Text('Calculate'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _aiChip(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        onPressed: onTap,
      ),
    );
  }

  Widget _miniKey(String label, {bool active = false, VoidCallback? onTap}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFF2563EB)
                  : const Color(0xFF171C28),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : Colors.white70,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buttonRow(List<Widget> children) {
    return Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _calcButton(
    String label,
    VoidCallback onTap, {
    required Color bg,
    Color fg = Colors.white,
    int flex = 1,
    double fontSize = 16,
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _numBtn(String label, VoidCallback onTap, {int flex = 1}) =>
      _calcButton(label, onTap,
          bg: const Color(0xFF1C2230), fontSize: 20, flex: flex);

  Widget _sciBtn(String label, VoidCallback onTap) => _calcButton(
        label,
        onTap,
        bg: const Color(0xFF141824),
        fg: const Color(0xFFA5B4FC),
        fontSize: 14,
      );

  Widget _opBtn(String label, VoidCallback onTap) => _calcButton(
        label,
        onTap,
        bg: const Color(0xFF1E293B),
        fg: const Color(0xFF60A5FA),
        fontSize: 21,
      );

  Widget _actionBtn(String label, VoidCallback onTap, {required Color color}) =>
      _calcButton(label, onTap, bg: color, fontSize: 18);
}

class _TopBadgeButton extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback? onTap;

  const _TopBadgeButton({
    required this.label,
    required this.active,
    this.color = const Color(0xFF60A5FA),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withAlpha(38),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(140)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }
}
