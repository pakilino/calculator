import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'engine/scientific_math_engine.dart';
import 'services/gemini_ai_service.dart';
import 'screens/graph_plot_screen.dart';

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
      home: const StartupSplashScreen(),
    );
  }
}

class StartupSplashScreen extends StatefulWidget {
  const StartupSplashScreen({super.key});

  @override
  State<StartupSplashScreen> createState() => _StartupSplashScreenState();
}

class _StartupSplashScreenState extends State<StartupSplashScreen> {
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _navigationTimer = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const CalculatorHomePage(),
        ),
      );
    });
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF101D3A), Color(0xFF0B0E14), Color(0xFF071A36)],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 116,
                height: 116,
                decoration: BoxDecoration(
                  color: const Color(0xFF162B55),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFF42BDF5), width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x6642BDF5),
                      blurRadius: 30,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.calculate_rounded,
                  size: 72,
                  color: Color(0xFF8BE9FF),
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'SciVision AI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'SCIENTIFIC CALCULATOR',
                style: TextStyle(
                  color: Color(0xFF8AB8F5),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(height: 48),
              const Text(
                'Developed by',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 6),
              const Text(
                'EDITEK SOLUTIONS',
                style: TextStyle(
                  color: Color(0xFF7DD3FC),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CalculationHistoryItem {
  final String expression;
  final String result;
  final DateTime timestamp;
  String note;

  CalculationHistoryItem({
    required this.expression,
    required this.result,
    required this.timestamp,
    this.note = '',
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

  Uint8List? _pendingImageBytes;
  String? _pendingImageName;
  String? _pendingImageMimeType;
  String _expression = '';
  String _result = '0';
  String _livePreview = '';
  String? _errorText;

  AngleUnit _angleUnit = AngleUnit.deg;
  bool _secondMode = false;
  bool _scientificMode = false;
  StateSetter? _historySheetSetState;
  bool _hyperbolicMode = false;
  bool _showAiPanel = false;
  bool _aiLoading = false;
  String _aiModelMode = 'auto';

  double _ans = 0.0;
  double _memory = 0.0;
  bool _hasMemory = false;

  final List<CalculationHistoryItem> _history = [];
  final List<_AiChatMessage> _aiMessages = [];

  static const String _historyStorageKey = 'scivision_calculation_history';
  static const int _maxHistoryRecords = 5000;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_historyStorageKey);
      if (saved == null || saved.isEmpty) return;
      final decoded = jsonDecode(saved);
      if (decoded is! List) return;
      final restored = decoded
          .whereType<Map>()
          .map((item) => CalculationHistoryItem(
                expression: item['expression']?.toString() ?? '',
                result: item['result']?.toString() ?? '',
                timestamp: DateTime.tryParse(item['timestamp']?.toString() ?? '') ??
                    DateTime.now(),
                note: item['note']?.toString() ?? '',
              ))
          .where((item) => item.expression.isNotEmpty && item.result.isNotEmpty)
          .toList();
      // History is stored newest-first, so retaining the first 5,000 keeps
      // the most recent calculations when loading older saved data.
      final limitedHistory = restored.take(_maxHistoryRecords).toList();
      final historyWasTrimmed = restored.length > limitedHistory.length;
      if (!mounted) return;
      setState(() {
        _history
          ..clear()
          ..addAll(limitedHistory);
      });
      if (historyWasTrimmed) {
        await _saveHistory();
      }
    } catch (_) {
      // Ignore corrupted saved history rather than preventing the calculator
      // from opening.
    }
  }

  void _trimHistory() {
    if (_history.length > _maxHistoryRecords) {
      _history.removeRange(_maxHistoryRecords, _history.length);
    }
  }

  Future<void> _saveHistory() async {
    _trimHistory();
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = _history
          .map((item) => {
                'expression': item.expression,
                'result': item.result,
                'timestamp': item.timestamp.toIso8601String(),
                'note': item.note,
              })
          .toList();
      await prefs.setString(_historyStorageKey, jsonEncode(saved));
    } catch (_) {
      // A storage failure should not interrupt calculator use.
    }
  }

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

  void _appendZeros(int count) {
    _appendToken(List<String>.filled(count, '0').join());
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

  String _completeOpenParentheses(String expression) {
    var depth = 0;
    for (final character in expression.split('')) {
      if (character == '(') {
        depth++;
      } else if (character == ')') {
        depth--;
        if (depth < 0) return expression;
      }
    }
    return depth > 0 ? expression + List.filled(depth, ')').join() : expression;
  }

  void _evaluate() {
    if (_expression.trim().isEmpty) return;

    final completedExpression = _completeOpenParentheses(_expression);
    if (completedExpression != _expression) {
      setState(() {
        _expression = completedExpression;
      });
    }

    try {
      final val = _engine.evaluate(
        completedExpression,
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
            expression: completedExpression,
            result: formatted,
            timestamp: DateTime.now(),
          ),
        );
        _trimHistory();
      });
      _saveHistory();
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
          _expression += ScientificMathEngine.formatNumber(_memory).replaceAll(',', '');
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
      final ai = GeminiAiService();
      final response = await ai.solveOrExplain(
        prompt: prompt,
        currentExpression: _expression,
        currentResult: _result,
        angleUnit: _angleUnit,
        modelMode: _aiModelMode,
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
        imageQuality: 75,
        maxWidth: 1600,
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

  Future<void> _takeHistoryExpression(CalculationHistoryItem item) async {
    setState(() {
      _expression = item.expression;
      _result = item.result;
      _errorText = null;
      _updateLivePreview();
    });
  }

  void _takeHistoryResult(CalculationHistoryItem item) {
    final rawResult = item.result.replaceAll(',', '');
    setState(() {
      _expression = rawResult;
      _result = item.result;
      _errorText = null;
      _updateLivePreview();
    });
  }

  Future<void> _copyHistoryValue(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied')),
    );
  }

  void _showHistoryCopyMenu(CalculationHistoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF151923),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            const ListTile(
              title: Text('Copy', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            ListTile(
              leading: const Icon(Icons.functions),
              title: const Text('Copy expression'),
              onTap: () {
                Navigator.pop(sheetContext);
                _copyHistoryValue(item.expression, 'Expression');
              },
            ),
            ListTile(
              leading: const Icon(Icons.calculate_outlined),
              title: const Text('Copy result'),
              onTap: () {
                Navigator.pop(sheetContext);
                _copyHistoryValue(item.result, 'Result');
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all),
              title: const Text('Copy expression and result'),
              onTap: () {
                Navigator.pop(sheetContext);
                _copyHistoryValue(
                  '${item.expression} = ${item.result}',
                  'Calculation',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editHistoryNote(CalculationHistoryItem item) async {
    final controller = TextEditingController(text: item.note);
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF171C28),
        title: const Text('History note'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Add a note to this calculation...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (shouldSave == true && mounted) {
      setState(() => item.note = controller.text.trim());
      await _saveHistory();
    }
    controller.dispose();
  }

  Future<void> _deleteHistoryItem(CalculationHistoryItem item) async {
    // Remove the selected record immediately and refresh the open history
    // sheet without requiring the user to close it.
    if (!_history.contains(item)) return;
    setState(() => _history.remove(item));
    _historySheetSetState?.call(() {});
    await _saveHistory();
  }

  void _showHistoryItemActions(CalculationHistoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF151923),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatExpressionForDisplay(item.expression),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '= ${item.result}',
                    style: const TextStyle(
                      color: Color(0xFF7FB3FF),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.input),
              title: const Text('Take expression'),
              onTap: () {
                Navigator.pop(sheetContext);
                _takeHistoryExpression(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.output),
              title: const Text('Take result'),
              onTap: () {
                Navigator.pop(sheetContext);
                _takeHistoryResult(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all),
              title: const Text('Copy'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(sheetContext);
                _showHistoryCopyMenu(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final noteText = item.note.trim().isEmpty
                    ? ''
                    : '\nNote: ${item.note.trim()}';
                await Share.share(
                  '${item.expression} = ${item.result}\n'
                  '${_formatHistoryTimestamp(item.timestamp)}$noteText',
                  subject: 'Calculator result',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.note_alt_outlined),
              title: Text(item.note.isEmpty ? 'Add note' : 'Edit note'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editHistoryNote(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteHistoryItem(item);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF151923),
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          _historySheetSetState = setSheetState;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                height: MediaQuery.of(sheetContext).size.height * 0.72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calculation History (${_history.length})',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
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
                                    _formatExpressionForDisplay(item.expression),
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '= ${item.result}',
                                        style: const TextStyle(
                                          color: Color(0xFF7FB3FF),
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _formatHistoryTimestamp(item.timestamp),
                                        style: const TextStyle(
                                          color: Colors.white38,
                                          fontSize: 11,
                                        ),
                                      ),
                                      if (item.note.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          'Note: ${item.note}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF93C5FD),
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  onTap: () {
                                    setState(() {
                                      _expression = item.expression;
                                      _result = item.result;
                                      _updateLivePreview();
                                    });
                                    Navigator.pop(sheetContext);
                                  },
                                  onLongPress: () => _showHistoryItemActions(item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => _historySheetSetState = null);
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
            tooltip: 'Graph plotter',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GraphPlotScreen()),
            ),
            icon: const Icon(Icons.show_chart),
          ),
          IconButton(
            tooltip: 'History',
            onPressed: _showHistorySheet,
            icon: const Icon(Icons.history),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Tooltip(
              message: 'AI connected through a protected server',
              child: Icon(Icons.cloud_done_outlined, color: Colors.greenAccent),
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

  String _formatHistoryTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final date = '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    final time = '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date  $time';
  }

  String _formatExpressionForDisplay(String expression) {
    final grouped = expression.replaceAllMapped(
      RegExp(r'\d+(?:\.\d*)?(?:[eE][+-]?\d+)?'),
      (match) {
        final number = match.group(0)!;
        final exponentMatch = RegExp(r'([eE][+-]?\d+)$').firstMatch(number);
        final exponent = exponentMatch?.group(0) ?? '';
        final mantissa = exponent.isEmpty
            ? number
            : number.substring(0, number.length - exponent.length);
        final decimalIndex = mantissa.indexOf('.');
        final integerPart = decimalIndex < 0
            ? mantissa
            : mantissa.substring(0, decimalIndex);
        final decimalPart = decimalIndex < 0
            ? ''
            : mantissa.substring(decimalIndex);
        final formattedInteger = integerPart.replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => ',',
        );
        return '$formattedInteger$decimalPart$exponent';
      },
    );
    // The engine uses '*' internally, but the calculator always displays '×'.
    return grouped.replaceAll('*', '×');
  }

  void _copySelectedDisplayText(
    String source,
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    if (cause != SelectionChangedCause.longPress || selection.isCollapsed) {
      return;
    }
    final start = selection.start.clamp(0, source.length).toInt();
    final end = selection.end.clamp(0, source.length).toInt();
    if (start >= end) return;
    Clipboard.setData(ClipboardData(text: source.substring(start, end)));
  }

  Widget _buildDisplay() {
    final expressionText =
        _expression.isEmpty ? '0' : _formatExpressionForDisplay(_expression);
    final answerText = _errorText ?? _result;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      color: const Color(0xFF10141E),
      child: Column(
        children: [
          // Larger expression display. Long-press selects and copies text.
          Container(
            width: double.infinity,
            height: 100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF171E2B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            alignment: Alignment.bottomRight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: SelectableText(
                expressionText,
                onSelectionChanged: (selection, cause) =>
                    _copySelectedDisplayText(expressionText, selection, cause),
                style: TextStyle(
                  fontSize: 24,
                  color: _expression.isEmpty ? Colors.white38 : Colors.white,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Smaller, separate answer display.
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1020),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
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
                const Spacer(),
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: SelectableText(
                      answerText,
                      onSelectionChanged: (selection, cause) =>
                          _copySelectedDisplayText(answerText, selection, cause),
                      style: TextStyle(
                        fontSize: _errorText != null ? 16 : 30,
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
          ),
          if (_livePreview.isNotEmpty && _errorText == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _livePreview,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF7FB3FF),
                ),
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

    final basicRows = <List<Widget>>[
      [
        _actionBtn('AC', _clearAll, color: const Color(0xFF7F1D1D)),
        _actionBtn('X', _backspace, color: const Color(0xFF283144)),
        _actionBtn('%', () => _appendToken('%'),
            color: const Color(0xFF283144)),
        _opBtn('÷', () => _appendToken('/')),
      ],
      [
        _numBtn('7', () => _appendToken('7'),
            onLongPress: () => _appendZeros(7)),
        _numBtn('8', () => _appendToken('8'),
            onLongPress: () => _appendZeros(8)),
        _numBtn('9', () => _appendToken('9'),
            onLongPress: () => _appendZeros(9)),
        _opBtn('×', () => _appendToken('*')),
      ],
      [
        _numBtn('4', () => _appendToken('4'),
            onLongPress: () => _appendZeros(4)),
        _numBtn('5', () => _appendToken('5'),
            onLongPress: () => _appendZeros(5)),
        _numBtn('6', () => _appendToken('6'),
            onLongPress: () => _appendZeros(6)),
        _opBtn('−', () => _appendToken('-')),
      ],
      [
        _numBtn('1', () => _appendToken('1')),
        _numBtn('2', () => _appendToken('2'),
            onLongPress: () => _appendZeros(2)),
        _numBtn('3', () => _appendToken('3'),
            onLongPress: () => _appendZeros(3)),
        _opBtn('+', () => _appendToken('+')),
      ],
      [
        _opBtn('(', () => _appendToken('(')),
        _opBtn(')', () => _appendToken(')')),
        _numBtn('0', () => _appendToken('0')),
        _numBtn('.', () => _appendToken('.')),
      ],
      [
        _actionBtn('=', _evaluate, color: const Color(0xFF2563EB)),
      ],
    ];

    final scientificRows = <List<Widget>>[
      [
        _sciBtn(_secondMode ? '2nd ✓' : '2nd',
            () => setState(() => _secondMode = !_secondMode)),
        _sciBtn(_hyperbolicMode ? 'HYP ✓' : 'HYP',
            () => setState(() => _hyperbolicMode = !_hyperbolicMode)),
        _sciBtn(trigSin.replaceAll('(', ''), () => _appendToken(trigSin)),
        _sciBtn(trigCos.replaceAll('(', ''), () => _appendToken(trigCos)),
        _sciBtn(trigTan.replaceAll('(', ''), () => _appendToken(trigTan)),
      ],
      [
        _sciBtn(_secondMode ? '10^x' : 'log',
            () => _appendToken(_secondMode ? '10^' : 'log(')),
        _sciBtn(_secondMode ? 'e^x' : 'ln',
            () => _appendToken(_secondMode ? 'exp(' : 'ln(')),
        _sciBtn(_secondMode ? 'x³' : 'x²',
            () => _appendToken(_secondMode ? '^3' : '^2')),
        _sciBtn(_secondMode ? '∛x' : '√x',
            () => _appendToken(_secondMode ? 'cbrt(' : 'sqrt(')),
        _sciBtn(_secondMode ? 'nPr' : 'nCr',
            () => _appendToken(_secondMode ? 'nPr(' : 'nCr(')),
      ],
      [
        _sciBtn('x^y', () => _appendToken('^')),
        _sciBtn('n!', () => _appendToken('!')),
        _sciBtn('(', () => _appendToken('(')),
        _sciBtn(')', () => _appendToken(')')),
        _sciBtn(',', () => _appendToken(',')),
      ],
      [
        _sciBtn('π', () => _appendToken('π')),
        _sciBtn(_secondMode ? 'φ' : 'e',
            () => _appendToken(_secondMode ? 'φ' : 'e')),
        _sciBtn('mod', () => _appendToken(' mod ')),
        _sciBtn('abs', () => _appendToken('abs(')),
        _sciBtn('log₂', () => _appendToken('log2(')),
      ],
      [
        _sciBtn('Ans', () => _appendToken('Ans')),
        _sciBtn('1/x', () => _appendToken('1/(')),
        _sciBtn('sin⁻¹', () => _appendToken('asin(')),
        _sciBtn('cos⁻¹', () => _appendToken('acos(')),
        _sciBtn('tan⁻¹', () => _appendToken('atan(')),
      ],
    ];

    final rows = _scientificMode ? scientificRows : basicRows;

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                for (final row in rows) _buttonRow(row),
              ],
            ),
          ),
          // A single side arrow switches between two mutually exclusive,
          // full-area keypads. The calculator expression remains untouched.
          SizedBox(
            width: 38,
            child: Center(
              child: IconButton(
                tooltip: _scientificMode
                    ? 'Show basic keypad'
                    : 'Show scientific keypad',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _scientificMode = !_scientificMode;
                }),
                icon: Icon(
                  _scientificMode
                      ? Icons.arrow_back_ios_new
                      : Icons.arrow_forward_ios,
                  color: const Color(0xFF93C5FD),
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiPanel() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome, size: 18, color: Color(0xFF93C5FD)),
              const SizedBox(width: 8),
              const Text('AI model', style: TextStyle(color: Colors.white70)),
              const Spacer(),
              DropdownButton<String>(
                value: _aiModelMode,
                dropdownColor: const Color(0xFF171C28),
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'auto', child: Text('Auto')),
                  DropdownMenuItem(value: 'gemini-3.1-flash-lite', child: Text('Gemini 3.1 Flash-Lite')),
                  DropdownMenuItem(value: 'gemini-3.5-flash', child: Text('Gemini 3.5 Flash')),
                ],
                onChanged: _aiLoading
                    ? null
                    : (value) {
                        if (value != null) setState(() => _aiModelMode = value);
                      },
              ),
            ],
          ),
        ),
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
                      'Ask a question or attach a photo of a printed or handwritten problem. AI-generated formulas can be loaded directly into the calculator.',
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
    String? secondaryLabel,
    VoidCallback? onLongPress,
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
            onLongPress: onLongPress == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onLongPress();
                  },
            child: Center(
              child: secondaryLabel == null
                  ? Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: fg,
                            fontSize: fontSize,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          secondaryLabel,
                          style: TextStyle(
                            color: fg.withOpacity(0.72),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _numBtn(
    String label,
    VoidCallback onTap, {
    int flex = 1,
    String? secondaryLabel,
    VoidCallback? onLongPress,
  }) =>
      _calcButton(
        label,
        onTap,
        bg: const Color(0xFF1C2230),
        fontSize: 20,
        flex: flex,
        secondaryLabel: secondaryLabel,
        onLongPress: onLongPress,
      );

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
).firstMatch(number);
        final exponent = exponentMatch?.group(0) ?? '';
        final mantissa = exponent.isEmpty
            ? number
            : number.substring(0, number.length - exponent.length);
        final decimalIndex = mantissa.indexOf('.');
        final integerPart = decimalIndex < 0
            ? mantissa
            : mantissa.substring(0, decimalIndex);
        final decimalPart = decimalIndex < 0
            ? ''
            : mantissa.substring(decimalIndex);
        final grouped = integerPart.replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => ',',
        ).replaceAll('*', '×');
        return '$grouped$decimalPart$exponent';
      },
    );
  }

  void _copySelectedDisplayText(
    String source,
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    if (cause != SelectionChangedCause.longPress || selection.isCollapsed) {
      return;
    }
    final start = selection.start.clamp(0, source.length).toInt();
    final end = selection.end.clamp(0, source.length).toInt();
    if (start >= end) return;
    Clipboard.setData(ClipboardData(text: source.substring(start, end)));
  }

  Widget _buildDisplay() {
    final expressionText =
        _expression.isEmpty ? '0' : _formatExpressionForDisplay(_expression);
    final answerText = _errorText ?? _result;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      color: const Color(0xFF10141E),
      child: Column(
        children: [
          // Larger expression display. Long-press selects and copies text.
          Container(
            width: double.infinity,
            height: 100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF171E2B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            alignment: Alignment.bottomRight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: SelectableText(
                expressionText,
                onSelectionChanged: (selection, cause) =>
                    _copySelectedDisplayText(expressionText, selection, cause),
                style: TextStyle(
                  fontSize: 24,
                  color: _expression.isEmpty ? Colors.white38 : Colors.white,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Smaller, separate answer display.
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1020),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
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
                const Spacer(),
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: SelectableText(
                      answerText,
                      onSelectionChanged: (selection, cause) =>
                          _copySelectedDisplayText(answerText, selection, cause),
                      style: TextStyle(
                        fontSize: _errorText != null ? 16 : 30,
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
          ),
          if (_livePreview.isNotEmpty && _errorText == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _livePreview,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF7FB3FF),
                ),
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

    final basicRows = <List<Widget>>[
      [
        _actionBtn('AC', _clearAll, color: const Color(0xFF7F1D1D)),
        _actionBtn('⌫', _backspace, color: const Color(0xFF283144)),
        _actionBtn('%', () => _appendToken('%'),
            color: const Color(0xFF283144)),
        _opBtn('÷', () => _appendToken('/')),
      ],
      [
        _numBtn('7', () => _appendToken('7'),
            onLongPress: () => _appendZeros(7)),
        _numBtn('8', () => _appendToken('8'),
            onLongPress: () => _appendZeros(8)),
        _numBtn('9', () => _appendToken('9'),
            onLongPress: () => _appendZeros(9)),
        _opBtn('×', () => _appendToken('*')),
      ],
      [
        _numBtn('4', () => _appendToken('4'),
            onLongPress: () => _appendZeros(4)),
        _numBtn('5', () => _appendToken('5'),
            onLongPress: () => _appendZeros(5)),
        _numBtn('6', () => _appendToken('6'),
            onLongPress: () => _appendZeros(6)),
        _opBtn('−', () => _appendToken('-')),
      ],
      [
        _numBtn('1', () => _appendToken('1')),
        _numBtn('2', () => _appendToken('2'),
            onLongPress: () => _appendZeros(2)),
        _numBtn('3', () => _appendToken('3'),
            onLongPress: () => _appendZeros(3)),
        _opBtn('+', () => _appendToken('+')),
      ],
      [
        _numBtn('0', () => _appendToken('0'), flex: 2),
        _numBtn('.', () => _appendToken('.')),
        _actionBtn('=', _evaluate, color: const Color(0xFF2563EB)),
      ],
    ];

    final scientificRows = <List<Widget>>[
      [
        _sciBtn(_secondMode ? '2nd ✓' : '2nd',
            () => setState(() => _secondMode = !_secondMode)),
        _sciBtn(_hyperbolicMode ? 'HYP ✓' : 'HYP',
            () => setState(() => _hyperbolicMode = !_hyperbolicMode)),
        _sciBtn(trigSin.replaceAll('(', ''), () => _appendToken(trigSin)),
        _sciBtn(trigCos.replaceAll('(', ''), () => _appendToken(trigCos)),
        _sciBtn(trigTan.replaceAll('(', ''), () => _appendToken(trigTan)),
      ],
      [
        _sciBtn(_secondMode ? '10^x' : 'log',
            () => _appendToken(_secondMode ? '10^' : 'log(')),
        _sciBtn(_secondMode ? 'e^x' : 'ln',
            () => _appendToken(_secondMode ? 'exp(' : 'ln(')),
        _sciBtn(_secondMode ? 'x³' : 'x²',
            () => _appendToken(_secondMode ? '^3' : '^2')),
        _sciBtn(_secondMode ? '∛x' : '√x',
            () => _appendToken(_secondMode ? 'cbrt(' : 'sqrt(')),
        _sciBtn(_secondMode ? 'nPr' : 'nCr',
            () => _appendToken(_secondMode ? 'nPr(' : 'nCr(')),
      ],
      [
        _sciBtn('x^y', () => _appendToken('^')),
        _sciBtn('n!', () => _appendToken('!')),
        _sciBtn('(', () => _appendToken('(')),
        _sciBtn(')', () => _appendToken(')')),
        _sciBtn(',', () => _appendToken(',')),
      ],
      [
        _sciBtn('π', () => _appendToken('π')),
        _sciBtn(_secondMode ? 'φ' : 'e',
            () => _appendToken(_secondMode ? 'φ' : 'e')),
        _sciBtn('mod', () => _appendToken(' mod ')),
        _sciBtn('abs', () => _appendToken('abs(')),
        _sciBtn('log₂', () => _appendToken('log2(')),
      ],
      [
        _sciBtn('Ans', () => _appendToken('Ans')),
        _sciBtn('1/x', () => _appendToken('1/(')),
        _sciBtn('sin⁻¹', () => _appendToken('asin(')),
        _sciBtn('cos⁻¹', () => _appendToken('acos(')),
        _sciBtn('tan⁻¹', () => _appendToken('atan(')),
      ],
    ];

    final rows = _scientificMode ? scientificRows : basicRows;

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                for (final row in rows) _buttonRow(row),
              ],
            ),
          ),
          // A single side arrow switches between two mutually exclusive,
          // full-area keypads. The calculator expression remains untouched.
          SizedBox(
            width: 38,
            child: Center(
              child: IconButton(
                tooltip: _scientificMode
                    ? 'Show basic keypad'
                    : 'Show scientific keypad',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _scientificMode = !_scientificMode;
                }),
                icon: Icon(
                  _scientificMode
                      ? Icons.arrow_back_ios_new
                      : Icons.arrow_forward_ios,
                  color: const Color(0xFF93C5FD),
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiPanel() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome, size: 18, color: Color(0xFF93C5FD)),
              const SizedBox(width: 8),
              const Text('AI model', style: TextStyle(color: Colors.white70)),
              const Spacer(),
              DropdownButton<String>(
                value: _aiModelMode,
                dropdownColor: const Color(0xFF171C28),
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'auto', child: Text('Auto')),
                  DropdownMenuItem(value: 'gemini-3.1-flash-lite', child: Text('Gemini 3.1 Flash-Lite')),
                  DropdownMenuItem(value: 'gemini-3.5-flash', child: Text('Gemini 3.5 Flash')),
                ],
                onChanged: _aiLoading
                    ? null
                    : (value) {
                        if (value != null) setState(() => _aiModelMode = value);
                      },
              ),
            ],
          ),
        ),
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
                      'Ask a question or attach a photo of a printed or handwritten problem. AI-generated formulas can be loaded directly into the calculator.',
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
    String? secondaryLabel,
    VoidCallback? onLongPress,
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
            onLongPress: onLongPress == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onLongPress();
                  },
            child: Center(
              child: secondaryLabel == null
                  ? Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: fg,
                            fontSize: fontSize,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          secondaryLabel,
                          style: TextStyle(
                            color: fg.withOpacity(0.72),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _numBtn(
    String label,
    VoidCallback onTap, {
    int flex = 1,
    String? secondaryLabel,
    VoidCallback? onLongPress,
  }) =>
      _calcButton(
        label,
        onTap,
        bg: const Color(0xFF1C2230),
        fontSize: 20,
        flex: flex,
        secondaryLabel: secondaryLabel,
        onLongPress: onLongPress,
      );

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
