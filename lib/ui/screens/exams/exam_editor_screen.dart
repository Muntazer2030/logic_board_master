import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';
import '../../widgets/truth_table_view.dart';

/// Build an exam out of multiple-choice questions and circuit-building tasks.
class ExamEditorScreen extends StatefulWidget {
  const ExamEditorScreen({super.key, required this.api, this.examId});

  final Api api;
  final int? examId;

  bool get isEditing => examId != null;

  @override
  State<ExamEditorScreen> createState() => _ExamEditorScreenState();
}

class _ExamEditorScreenState extends State<ExamEditorScreen> {
  final _nameController = TextEditingController();
  final _minutesController = TextEditingController(text: '10');

  List<Map<String, dynamic>> _questions = [];
  /// True once students have sat this exam: the questions are then frozen
  /// so the recorded marks keep referring to the paper they answered.
  bool _hasResults = false;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isEditing) _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final exam = await widget.api.fetchExam(widget.examId!);
      if (!mounted) return;
      setState(() {
        _nameController.text = exam['examName']?.toString() ?? '';
        _minutesController.text =
            '${((exam['timeLimit'] as num?)?.toInt() ?? 600) ~/ 60}';
        _questions = ((exam['questions'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _hasResults = exam['hasResults'] == true;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  int get _totalMarks => _questions.fold<int>(
        0,
        (sum, q) => sum + ((q['grade'] as num?)?.toInt() ?? 0),
      );

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showSnack(context, 'Give the exam a name first', isError: true);
      return;
    }
    if (_questions.isEmpty) {
      showSnack(context, 'Add at least one question', isError: true);
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    final payload = {
      'examName': name,
      'timeLimit': (int.tryParse(_minutesController.text.trim()) ?? 10) * 60,
      'questions': _questions,
    };

    try {
      if (widget.isEditing) {
        await widget.api.updateExam(widget.examId!, payload);
      } else {
        await widget.api.createExam(payload);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
      showSnack(context, 'Exam saved');
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addOrEditMcq({Map<String, dynamic>? existing, int? index}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _McqDialog(existing: existing),
    );
    if (result == null) return;
    setState(() {
      if (index != null) {
        _questions[index] = result;
      } else {
        _questions.add(result);
      }
    });
  }

  Future<void> _addOrEditCircuit({Map<String, dynamic>? existing, int? index}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CircuitDialog(existing: existing),
    );
    if (result == null) return;
    setState(() {
      if (index != null) {
        _questions[index] = result;
      } else {
        _questions.add(result);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit exam' : 'New exam'),
        actions: [
          TextButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    height: 14,
                    width: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check, size: 18),
            label: const Text('Save'),
          ),
          const SizedBox(width: Insets.sm),
        ],
      ),
      body: SafeArea(
        child: _isLoading ? const LoadingState() : _buildForm(),
      ),
    );
  }

  Widget _buildForm() {
    return ListView(
      padding: const EdgeInsets.all(Insets.md),
      children: [
        MaxWidth(
          maxWidth: 700,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Exam name',
                        prefixIcon: Icon(Icons.title),
                      ),
                    ),
                    const SizedBox(height: Insets.md),
                    TextField(
                      controller: _minutesController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Time limit (minutes)',
                        prefixIcon: Icon(Icons.timer_outlined),
                        helperText: 'Counts down once, for the whole exam',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Insets.lg),

              SectionHeader(
                'Questions (${_questions.length})',
                subtitle: '$_totalMarks marks total',
              ),
              if (_hasResults) ...[
                const _FrozenNotice(),
                const SizedBox(height: Insets.md),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _hasResults ? null : () => _addOrEditMcq(),
                      icon: const Icon(Icons.list_alt, size: 16, color: accentColor),
                      label: const Text('Add multiple choice'),
                    ),
                  ),
                  const SizedBox(width: Insets.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _hasResults ? null : () => _addOrEditCircuit(),
                      icon: const Icon(Icons.memory, size: 16, color: warningColor),
                      label: const Text('Add circuit task'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Insets.md),

              if (_questions.isEmpty)
                const AppCard(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: Insets.lg),
                    child: Center(
                      child: Text(
                        'No questions yet.',
                        style: TextStyle(color: whiteColor2, fontSize: 13),
                      ),
                    ),
                  ),
                )
              else
                // Drag to reorder: question order is what students see.
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _questions.length,
                  onReorder: (oldIndex, newIndex) {
                    if (_hasResults) return;
                    setState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final item = _questions.removeAt(oldIndex);
                      _questions.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final question = _questions[index];
                    final isMcq = question['questionType'] == 'MCQ';
                    return Padding(
                      key: ValueKey('q$index-${question['questionText']}'),
                      padding: const EdgeInsets.only(bottom: Insets.sm),
                      child: _QuestionCard(
                        question: question,
                        index: index,
                        locked: _hasResults,
                        onTap: () => isMcq
                            ? _addOrEditMcq(existing: question, index: index)
                            : _addOrEditCircuit(existing: question, index: index),
                        onDelete: () => setState(() => _questions.removeAt(index)),
                      ),
                    );
                  },
                ),

              if (_error != null) ...[
                const SizedBox(height: Insets.md),
                Text(
                  _error!,
                  style: const TextStyle(color: redColor, fontSize: 13),
                ),
              ],
              const SizedBox(height: Insets.xl),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.index,
    required this.onTap,
    required this.onDelete,
    this.locked = false,
  });

  final Map<String, dynamic> question;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  /// Set once the exam has results: the question can be read, not changed.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final isMcq = question['questionType'] == 'MCQ';
    final tint = isMcq ? accentColor : warningColor;

    return AppCard(
      onTap: locked ? null : onTap,
      padding: const EdgeInsets.all(Insets.sm + 4),
      child: Row(
        children: [
          if (locked)
            const Padding(
              padding: EdgeInsets.only(right: Insets.sm),
              child: Icon(Icons.lock_outline, color: whiteColor2, size: 18),
            )
          else
            ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(right: Insets.sm),
              child: Icon(Icons.drag_indicator, color: whiteColor2, size: 20),
            ),
          ),
          Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.15),
              borderRadius: Corners.smRadius,
            ),
            child: Icon(isMcq ? Icons.list_alt : Icons.memory, color: tint, size: 18),
          ),
          const SizedBox(width: Insets.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}. ${question['questionText']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isMcq
                      ? 'Answer: ${question['answer']}'
                      : 'Circuit · ${((question['truthTable']?['table'] as List?)?.length ?? 0)} rows',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
              ],
            ),
          ),
          StatusPill(label: '${question['grade']}', color: whiteColor2),
          if (!locked)
            IconButton(
              icon: const Icon(Icons.close, size: 18, color: redColor),
              onPressed: onDelete,
            ),
        ],
      ),
    );
  }
}


/// Shown when an exam already has recorded results.
class _FrozenNotice extends StatelessWidget {
  const _FrozenNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.sm + 4),
      decoration: BoxDecoration(
        color: warningColor.withValues(alpha: 0.10),
        borderRadius: Corners.smRadius,
        border: Border.all(color: warningColor.withValues(alpha: 0.35)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: warningColor, size: 18),
          SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              'Students have already sat this exam, so its questions are locked '
              '— the recorded marks refer to this paper. The name and time '
              'limit can still be changed. Create a new exam for the next '
              'sitting.',
              style: TextStyle(color: whiteColor, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// MCQ dialog
// ---------------------------------------------------------------------------
class _McqDialog extends StatefulWidget {
  const _McqDialog({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_McqDialog> createState() => _McqDialogState();
}

class _McqDialogState extends State<_McqDialog> {
  final _questionController = TextEditingController();
  final _gradeController = TextEditingController(text: '10');
  final List<TextEditingController> _options =
      List.generate(4, (_) => TextEditingController());
  int? _correctIndex;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _questionController.text = existing['questionText']?.toString() ?? '';
      _gradeController.text = '${existing['grade'] ?? 10}';
      final answers = ((existing['answers'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      for (var i = 0; i < _options.length && i < answers.length; i++) {
        _options[i].text = answers[i];
      }
      _correctIndex = answers.indexOf(existing['answer']?.toString() ?? '');
      if (_correctIndex == -1) _correctIndex = null;
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    _gradeController.dispose();
    for (final controller in _options) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final text = _questionController.text.trim();
    final filled = _options.map((c) => c.text.trim()).toList();
    final used = filled.where((o) => o.isNotEmpty).toList();

    if (text.isEmpty) {
      showSnack(context, 'Write the question first', isError: true);
      return;
    }
    if (used.length < 2) {
      showSnack(context, 'Give at least two options', isError: true);
      return;
    }
    if (_correctIndex == null || filled[_correctIndex!].isEmpty) {
      showSnack(context, 'Mark which option is correct', isError: true);
      return;
    }

    Navigator.pop(context, {
      'questionType': 'MCQ',
      'questionText': text,
      'answers': used,
      'answer': filled[_correctIndex!],
      'grade': int.tryParse(_gradeController.text.trim()) ?? 10,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Multiple choice question' : 'Edit question',
        style: const TextStyle(color: whiteColor, fontSize: 18),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _questionController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Question'),
              ),
              const SizedBox(height: Insets.md),
              const Text(
                'Options — tap the circle to mark the correct one',
                style: TextStyle(color: whiteColor2, fontSize: 12),
              ),
              const SizedBox(height: Insets.sm),
              // RadioGroup owns the selection; Radio.groupValue/onChanged were
              // deprecated after Flutter 3.32.
              RadioGroup<int>(
                groupValue: _correctIndex,
                onChanged: (value) => setState(() => _correctIndex = value),
                child: Column(
                  children: [
                    for (var i = 0; i < _options.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Insets.sm),
                        child: Row(
                          children: [
                            Radio<int>(value: i, activeColor: primaryColor),
                            Expanded(
                              child: TextField(
                                controller: _options[i],
                                decoration: InputDecoration(
                                  labelText: 'Option ${String.fromCharCode(65 + i)}',
                                  isDense: true,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Insets.sm),
              TextField(
                controller: _gradeController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Marks'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: whiteColor2)),
        ),
        ElevatedButton(onPressed: _save, child: const Text('Save question')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Circuit dialog
// ---------------------------------------------------------------------------
class _CircuitDialog extends StatefulWidget {
  const _CircuitDialog({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_CircuitDialog> createState() => _CircuitDialogState();
}

class _CircuitDialogState extends State<_CircuitDialog> {
  // These are the only names the board can drive and read. Offering anything
  // else would build a task the hardware cannot test.
  static const List<String> _availableInputs = ['A', 'B', 'C', 'D', 'E', 'F', 'S0', 'S1'];
  static const List<String> _availableOutputs = [
    'Y1', 'Y2', 'Y3', 'Y4', 'Y5', 'Y6', 'Y7', 'Y8',
  ];

  final _questionController = TextEditingController();
  final _gradeController = TextEditingController(text: '20');
  final _attemptsController = TextEditingController(text: '3');

  List<String> _inputs = ['A', 'B'];
  List<String> _outputs = ['Y1'];
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _questionController.text = existing['questionText']?.toString() ?? '';
      _gradeController.text = '${existing['grade'] ?? 20}';
      _attemptsController.text = '${existing['maxAttempts'] ?? 3}';
      final table = Map<String, dynamic>.from(existing['truthTable'] as Map? ?? {});
      _inputs = ((table['inputs'] as List?) ?? _inputs).map((e) => e.toString()).toList();
      _outputs =
          ((table['outputs'] as List?) ?? _outputs).map((e) => e.toString()).toList();
      _rows = ((table['table'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } else {
      _generateRows();
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    _gradeController.dispose();
    _attemptsController.dispose();
    super.dispose();
  }

  /// Enumerates every input combination, with all outputs starting at 0.
  void _generateRows() {
    if (_inputs.isEmpty || _outputs.isEmpty) return;
    _inputs.sort();
    _outputs.sort();

    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < (1 << _inputs.length); i++) {
      final row = <String, dynamic>{};
      for (var bit = 0; bit < _inputs.length; bit++) {
        row[_inputs[bit]] = (i >> (_inputs.length - 1 - bit)) & 1;
      }
      for (final output in _outputs) {
        row[output] = 0;
      }
      rows.add(row);
    }
    setState(() => _rows = rows);
  }

  void _save() {
    final text = _questionController.text.trim();
    if (text.isEmpty) {
      showSnack(context, 'Describe the task first', isError: true);
      return;
    }
    if (_rows.isEmpty) {
      showSnack(context, 'Generate the truth table first', isError: true);
      return;
    }

    Navigator.pop(context, {
      'questionType': 'circuit_simulation',
      'questionText': text,
      'truthTable': {
        'circuitName': text.length > 40 ? text.substring(0, 40) : text,
        'inputs': _inputs,
        'outputs': _outputs,
        'table': _rows,
      },
      'grade': int.tryParse(_gradeController.text.trim()) ?? 20,
      'maxAttempts': int.tryParse(_attemptsController.text.trim()) ?? 3,
    });
  }

  @override
  Widget build(BuildContext context) {
    final rowCount = 1 << _inputs.length;

    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Circuit task' : 'Edit circuit task',
        style: const TextStyle(color: whiteColor, fontSize: 18),
      ),
      content: SizedBox(
        width: 640,
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _questionController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'What should the student build?',
                ),
              ),
              const SizedBox(height: Insets.md),

              const Text(
                'Board inputs to drive',
                style: TextStyle(color: whiteColor2, fontSize: 12),
              ),
              const SizedBox(height: Insets.sm),
              Wrap(
                spacing: Insets.sm,
                children: [
                  for (final port in _availableInputs)
                    FilterChip(
                      label: Text(port),
                      selected: _inputs.contains(port),
                      selectedColor: warningColor,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: _inputs.contains(port) ? backgroundColor : whiteColor,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (selected) {
                        setState(() {
                          selected ? _inputs.add(port) : _inputs.remove(port);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: Insets.md),

              const Text(
                'Board outputs to read',
                style: TextStyle(color: whiteColor2, fontSize: 12),
              ),
              const SizedBox(height: Insets.sm),
              Wrap(
                spacing: Insets.sm,
                children: [
                  for (final port in _availableOutputs)
                    FilterChip(
                      label: Text(port),
                      selected: _outputs.contains(port),
                      selectedColor: primaryColor,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: _outputs.contains(port) ? backgroundColor : whiteColor,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (selected) {
                        setState(() {
                          selected ? _outputs.add(port) : _outputs.remove(port);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: Insets.md),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$rowCount rows · about ${(rowCount * 0.1).toStringAsFixed(1)}s to test',
                      style: const TextStyle(color: whiteColor2, fontSize: 12),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_inputs.isEmpty || _outputs.isEmpty)
                        ? null
                        : _generateRows,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Generate table'),
                  ),
                ],
              ),

              if (_rows.isNotEmpty) ...[
                const SizedBox(height: Insets.md),
                const Text(
                  'Set the expected output for each row',
                  style: TextStyle(color: whiteColor2, fontSize: 12),
                ),
                const SizedBox(height: Insets.sm),
                Container(
                  decoration: panelDecoration(fill: backgroundColor),
                  child: Column(
                    children: [
                      for (var i = 0; i < _rows.length; i++)
                        _RowEditor(
                          row: _rows[i],
                          inputs: _inputs,
                          outputs: _outputs,
                          isLast: i == _rows.length - 1,
                          onChanged: () => setState(() {}),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Insets.md),
                TruthTableView(
                  truthTable: {
                    'inputs': _inputs,
                    'outputs': _outputs,
                    'table': _rows,
                  },
                  maxRows: 4,
                ),
              ],

              const SizedBox(height: Insets.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _gradeController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Marks'),
                    ),
                  ),
                  const SizedBox(width: Insets.md),
                  Expanded(
                    child: TextField(
                      controller: _attemptsController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Tries allowed'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: whiteColor2)),
        ),
        ElevatedButton(onPressed: _save, child: const Text('Save task')),
      ],
    );
  }
}

class _RowEditor extends StatelessWidget {
  const _RowEditor({
    required this.row,
    required this.inputs,
    required this.outputs,
    required this.isLast,
    required this.onChanged,
  });

  final Map<String, dynamic> row;
  final List<String> inputs;
  final List<String> outputs;
  final bool isLast;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: 4),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: greyColor.withValues(alpha: 0.5))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              inputs.map((port) => '$port=${row[port]}').join('  '),
              style: const TextStyle(color: whiteColor2, fontSize: 13),
            ),
          ),
          for (final output in outputs)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  output,
                  style: const TextStyle(color: primaryColor, fontSize: 12),
                ),
                Switch(
                  value: row[output] == 1,
                  activeThumbColor: primaryColor,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (value) {
                    row[output] = value ? 1 : 0;
                    onChanged();
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }
}
