import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';

import 'MatrixUtils.dart';

class MatrixCalculatorScreen extends StatefulWidget {
  const MatrixCalculatorScreen({super.key});

  @override
  State<MatrixCalculatorScreen> createState() => _MatrixCalculatorScreenState();
}

class _MatrixCalculatorScreenState extends State<MatrixCalculatorScreen> {
  int rows = 3;
  int cols = 3;
  static const int maxDim = 6;
  static const int minDim = 1;

  bool isAugmented = true; // true => [A | b], false => A-only
  int precision = 4;

  late List<List<TextEditingController>> controllers;

  List<List<List<double>>> obeSnapshots = [];
  List<String> obeDescriptions = [];

  List<double> solution = [];
  String lastOperationLabel = '';

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  int get currentColumns => cols + (isAugmented ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  @override
  void dispose() {
    for (var row in controllers) {
      for (var c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _initControllers() {
    controllers = List.generate(rows,
        (_) => List.generate(currentColumns, (_) => TextEditingController(text: '0')));
  }

  void _resize(int newRows, int newCols) {
    final oldR = controllers.length;
    final oldC = controllers.isNotEmpty ? controllers[0].length : 0;
    final newC = newCols + (isAugmented ? 1 : 0);

    final next = List.generate(newRows,
        (i) => List.generate(newC, (j) => TextEditingController(text: '0')));

    for (int i = 0; i < min(newRows, oldR); i++) {
      for (int j = 0; j < min(newC, oldC); j++) {
        next[i][j].text = controllers[i][j].text;
      }
    }

    // dispose removed controllers
    for (int i = 0; i < oldR; i++) {
      for (int j = 0; j < oldC; j++) {
        if (i >= newRows || j >= newC) controllers[i][j].dispose();
      }
    }

    setState(() {
      rows = newRows;
      cols = newCols;
      controllers = next;
      solution = [];
      lastOperationLabel = '';
      obeSnapshots.clear();
      obeDescriptions.clear();
    });
  }

  void _toggleAugmented(bool wantAugmented) {
    if (wantAugmented == isAugmented) return;
    final oldCols = currentColumns;
    final newCols = cols + (wantAugmented ? 1 : 0);
    final next = List.generate(rows, (i) => List.generate(newCols, (j) => TextEditingController(text: '0')));
    for (int i = 0; i < rows; i++) {
      for (int j = 0; j < min(oldCols, newCols); j++) {
        next[i][j].text = controllers[i][j].text;
      }
    }
    for (var r in controllers) for (var c in r) c.dispose();
    setState(() {
      isAugmented = wantAugmented;
      controllers = next;
      solution = [];
      lastOperationLabel = '';
      obeSnapshots.clear();
      obeDescriptions.clear();
    });
  }

  double _parseCell(String text) {
    final t = text.trim();
    if (t.isEmpty) return 0.0;
    if (t.contains('/')) {
      final parts = t.split('/');
      if (parts.length == 2) {
        final a = double.tryParse(parts[0].trim());
        final b = double.tryParse(parts[1].trim());
        if (a != null && b != null && b != 0) return a / b;
      }
    }
    return double.tryParse(t.replaceAll(',', '.')) ?? 0.0;
  }

  List<List<double>> _readA() {
    return List.generate(rows, (i) => List.generate(cols, (j) => _parseCell(controllers[i][j].text)));
  }

  List<double>? _readB() {
    if (!isAugmented) return null;
    return List.generate(rows, (i) => _parseCell(controllers[i][cols].text));
  }

  void _recordOBE(List<List<double>> mat, String desc) {
    obeSnapshots.add(mat.map((r) => List<double>.from(r)).toList());
    obeDescriptions.add(desc);
  }

  void _computeRREFAndSolution() {
    obeSnapshots.clear();
    obeDescriptions.clear();

    if (isAugmented) {
      final A = _readA();
      final b = _readB()!;
      final aug = List.generate(rows, (i) => List.generate(cols + 1, (j) => j < cols ? A[i][j] : b[i]));

      final res = MatrixOps.rrefWithSteps(aug, hasRHS: true);

      final rawSnapshots = res['snapshots'];
      final rawDescs = res['descriptions'];
      final rref = res['rref'] as List<List<double>>;

      if (rawSnapshots is List) {
        for (int s = 0; s < rawSnapshots.length; s++) {
          final snapRaw = rawSnapshots[s];
          final snap = <List<double>>[];
          if (snapRaw is List) {
            for (var row in snapRaw) {
              if (row is List) {
                snap.add(row.map((v) => (v as num).toDouble()).toList());
              }
            }
          }
          final desc = (rawDescs is List && s < rawDescs.length) ? rawDescs[s].toString() : 'Langkah ${s + 1}';
          _recordOBE(snap, desc);
        }
      }

      final n = rows;
      final m = cols + 1;
      List<double> sol = List.filled(cols, double.nan);
      bool unique = true;

      for (int c = 0; c < cols; c++) {
        int prow = -1;
        for (int i = 0; i < n; i++) {
          if ((rref[i][c] - 1.0).abs() < 1e-9) {
            bool onlyPivot = true;
            for (int cc = 0; cc < cols; cc++) {
              if (cc != c && rref[i][cc].abs() > 1e-9) {
                onlyPivot = false;
                break;
              }
            }
            if (onlyPivot) {
              prow = i;
              break;
            }
          }
        }
        if (prow == -1) {
          unique = false;
          break;
        }
        sol[c] = rref[prow][cols];
      }

      setState(() {
        solution = unique ? sol : [];
        lastOperationLabel = unique ? 'Solusi tunggal' : 'Solusi parametrik / banyak solusi';
      });
    } else {
      final A = _readA();
      _recordOBE(A, 'Matriks A (mode normal)');
      setState(() {
        solution = [];
        lastOperationLabel = 'Mode A-only (tanpa b). Aktifkan [A | b] untuk menyelesaikan sistem.';
      });
    }
  }

  void _onCalculate() {
    _computeRREFAndSolution();
    if (obeSnapshots.isNotEmpty) {
      _showOBEViewer(0);
    }
  }

  void _clearAll() {
    for (var row in controllers) for (var c in row) c.text = '0';
    setState(() {
      solution = [];
      lastOperationLabel = '';
      obeSnapshots.clear();
      obeDescriptions.clear();
    });
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _onShowLUSteps() async {
    final A = _readA();
    if (!MatrixOps.isSquare(A)) {
      _showSnack('Untuk LU, A harus persegi (rows == cols).');
      return;
    }

    final b = _readB();
    final decomp = MatrixOps.luWithSteps(A);
    final decompSteps = (decomp != null && decomp['decompositionSteps'] != null)
        ? List<String>.from((decomp['decompositionSteps'] as List<dynamic>))
        : <String>[];

    final solveRes = (b != null) ? MatrixOps.luSolveToStringSteps(A, b) : {'solution': null, 'decompositionSteps': decompSteps, 'forwardSteps': <String>[], 'backwardSteps': <String>[]};
    final forwardSteps = List<String>.from(solveRes['forwardSteps'] ?? <String>[]);
    final backwardSteps = List<String>.from(solveRes['backwardSteps'] ?? <String>[]);
    final sol = solveRes['solution'] != null ? List<double>.from(solveRes['solution']) : null;

    await showDialog(
      context: context,
      builder: (ctx) {
        return DefaultTabController(
          length: 4,
          child: AlertDialog(
            title: const Text('Langkah LU & Penyelesaian'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TabBar(tabs: [
                    Tab(text: 'Dekomposisi'),
                    Tab(text: 'Forward'),
                    Tab(text: 'Backward'),
                    Tab(text: 'Solusi'),
                  ]),
                  SizedBox(
                    height: 360,
                    child: TabBarView(children: [
                      _stepsListView(decompSteps),
                      _stepsListView(forwardSteps),
                      _stepsListView(backwardSteps),
                      Padding(
                        padding: const EdgeInsets.all(6.0),
                        child: sol == null
                            ? const Text('Solusi tidak ditemukan atau tidak ada b')
                            : SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Solusi:', style: TextStyle(fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 10,
                                      children: List.generate(sol.length, (i) => Chip(label: Text('x${i + 1} = ${sol[i].toStringAsFixed(precision)}'))),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ]),
                  )
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
          ),
        );
      },
    );
  }

  Widget _stepsListView(List<String> steps) {
    if (steps.isEmpty) return const Center(child: Text('Tidak ada langkah.'));
    return ListView.separated(
      padding: const EdgeInsets.all(8),
      itemCount: steps.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, idx) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(10.0),
          child: SelectableText(steps[idx]),
        ),
      ),
    );
  }

  void _showOBEViewer(int start) {
    if (obeSnapshots.isEmpty) {
      _showSnack('Tekan HITUNG terlebih dahulu.');
      return;
    }
    int idx = start;
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx2, setInner) {
          final snap = obeSnapshots[idx];
          final desc = idx < obeDescriptions.length ? obeDescriptions[idx] : 'Langkah ${idx + 1}';
          return AlertDialog(
            title: Text('Langkah ${idx + 1}/${obeSnapshots.length}'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(desc, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      children: List.generate(snap.length, (i) {
                        return Row(
                          children: List.generate(snap[i].length, (j) {
                            final isResultCol = isAugmented && j == cols;
                            return Container(
                              width: isResultCol ? 96 : 80,
                              margin: const EdgeInsets.all(4),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isResultCol ? Colors.blue.shade50 : Colors.white,
                                border: Border.all(color: Colors.black12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(snap[i][j].toStringAsFixed(precision), textAlign: TextAlign.center),
                            );
                          }),
                        );
                      }),
                    ),
                  )
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: idx > 0 ? () => setInner(() => idx--) : null, child: const Text('Prev')),
              TextButton(onPressed: idx < obeSnapshots.length - 1 ? () => setInner(() => idx++) : null, child: const Text('Next')),
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
            ],
          );
        });
      },
    );
  }

  void _copySolutionCSV() {
    if (solution.isEmpty) {
      _showSnack('Belum ada');
      return;
    }
    final csv = solution.map((v) => v.toStringAsFixed(precision)).join(',');
    Clipboard.setData(ClipboardData(text: csv));
    _showSnack('Hasil disalin ke clipboard.');
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'Matrix Solver',
      applicationVersion: '1.0',
      children: const [Text('Kalkulator Matriks — untuk pembelajaran.')],
    );
  }

  Map<String, dynamic>? _getAandbIfSquare() {
    final A = _readA();
    if (!MatrixOps.isSquare(A)) return null;
    return {'A': A, 'b': _readB()};
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Kalkulator Matriks', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        IconButton(onPressed: _showAbout, icon: const Icon(Icons.info_outline)),
      ],
    );
  }

  Widget _buildMatrixCard() {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(isAugmented ? 'Input Matriks Diperluas ([A | b])' : 'Input Matriks A (normal)', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
            const SizedBox(width: 12),
            ToggleButtons(
              isSelected: [!isAugmented, isAugmented],
              onPressed: (index) => _toggleAugmented(index == 1),
              children: const [Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('A')), Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('[A | b]'))],
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            const Text('Baris:'),
            IconButton(onPressed: rows > minDim ? () => _resize(rows - 1, cols) : null, icon: const Icon(Icons.remove_circle_outline)),
            Text('$rows', style: const TextStyle(fontWeight: FontWeight.w600)),
            IconButton(onPressed: rows < maxDim ? () => _resize(rows + 1, cols) : null, icon: const Icon(Icons.add_circle_outline)),
            const SizedBox(width: 16),
            const Text('Kolom:'),
            IconButton(onPressed: cols > minDim ? () => _resize(rows, cols - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
            Text('$cols', style: const TextStyle(fontWeight: FontWeight.w600)),
            IconButton(onPressed: cols < maxDim ? () => _resize(rows, cols + 1) : null, icon: const Icon(Icons.add_circle_outline)),
            const Spacer(),
            FilledButton.icon(onPressed: _onCalculate, icon: const Icon(Icons.calculate), label: const Text('HITUNG')),
            const SizedBox(width: 8),
            OutlinedButton.icon(onPressed: _clearAll, icon: const Icon(Icons.refresh), label: const Text('Reset')),
            const SizedBox(width: 8),
            FilledButton.icon(onPressed: _fillExample, icon: const Icon(Icons.lightbulb_outline), label: const Text('Contoh')),
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final totalColumns = currentColumns;
            final gap = 8.0;
            final available = max(200.0, constraints.maxWidth - 40);
            final raw = (available - gap * (totalColumns - 1)) / totalColumns;
            final cellWidth = raw.clamp(64.0, 140.0);

            final header = Row(children: List.generate(totalColumns, (j) {
              final label = j < cols ? 'x${j + 1}' : (isAugmented ? 'Hasil (b)' : '');
              return Container(
                width: cellWidth,
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              );
            }));

            final rowsWidgets = List<Widget>.generate(rows, (i) {
              return Row(children: List.generate(totalColumns, (j) {
                return Container(
                  width: cellWidth,
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: TextFormField(
                    controller: controllers[i][j],
                    decoration: InputDecoration(isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,/]+'))],
                  ),
                );
              }));
            });

            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [header, const SizedBox(height: 4), ...rowsWidgets]);
          }),
        ]),
      ),
    );
  }

  void _fillExample() {
    final example = [
      [-2.0, 3.0, 0.0, 1.0],
      [3.0, -1.0, 5.0, 2.0],
      [4.0, 1.0, -4.0, 3.0]
    ];
    final r = min(rows, example.length);
    final c = min(currentColumns, example[0].length);
    setState(() {
      for (int i = 0; i < r; i++) {
        for (int j = 0; j < c; j++) {
          controllers[i][j].text = example[i][j].toString();
        }
      }
    });
  }

  Widget _buildSolutionCard() {
    final isSquare = MatrixOps.isSquare(_readA());
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.layers_outlined, color: Colors.deepPurple),
            const SizedBox(width: 8),
            Text('Hasil & Langkah', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.deepPurple, fontWeight: FontWeight.w700)),
            const Spacer(),
            IconButton(onPressed: () => setState(() => precision = precision == 4 ? 2 : 4), icon: const Icon(Icons.speed), tooltip: 'Toggle presisi'),
          ]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.deepPurple.shade50, borderRadius: BorderRadius.circular(8)),
            child: solution.isEmpty
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(isAugmented ? 'Hasil Akhir: belum ada solusi tunggal' : 'Mode A-only — tidak ada solusi tanpa b', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(lastOperationLabel, style: const TextStyle(color: Colors.black54)),
                  ])
                : Wrap(
                    spacing: 12,
                    children: List.generate(solution.length, (i) {
                      return Tooltip(
                        message: solution[i].toString(),
                        child: Container(
                          width: 140,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]),
                          child: Column(children: [
                            Text('x${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple)),
                            const SizedBox(height: 8),
                            SelectableText(solution[i].toStringAsFixed(precision), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.green)),
                          ]),
                        ),
                      );
                    }),
                  ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton.icon(onPressed: obeSnapshots.isNotEmpty ? () => _showOBEViewer(0) : null, icon: const Icon(Icons.playlist_play), label: const Text('Lihat Langkah OBE')),
            const SizedBox(width: 8),
            FilledButton.icon(onPressed: isSquare ? _onShowLUSteps : null, icon: const Icon(Icons.account_tree_outlined), label: const Text('Tampilkan Langkah LU')),
            const SizedBox(width: 8),
            OutlinedButton.icon(onPressed: solution.isNotEmpty ? _copySolutionCSV : null, icon: const Icon(Icons.copy), label: const Text('Copy Hasil')),
            const Spacer(),
            DropdownButton<int>(value: precision, items: [0, 2, 4, 6].map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(), onChanged: (v) => setState(() => precision = v ?? precision)),
            const SizedBox(width: 8),
            FilledButton.icon(onPressed: () {
              final ab = _getAandbIfSquare();
              if (ab == null) {
                _showSnack('A harus persegi untuk analisis (det/inverse).');
                return;
              }
              final A = ab['A'] as List<List<double>>;
              final det = MatrixOps.determinant(A);
              final cond = MatrixOps.conditionEstimate(A);
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Analisis Matriks A'),
                  content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Determinant: ${det.toStringAsPrecision(6)}'),
                    const SizedBox(height: 8),
                    Text('Condition estimate: ${cond != null ? cond.toStringAsFixed(4) : 'tidak tersedia'}'),
                    const SizedBox(height: 8),
                    Text(det.abs() < 1e-12 ? 'Matriks kemungkinan singular atau hampir singular.' : 'Matriks terlihat invertible.'),
                  ]),
                  actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
                ),
              );
            }, icon: const Icon(Icons.analytics_outlined), label: const Text('Analisis A')),
          ]),
          const SizedBox(height: 12),
          _buildMatrixPreview(),
        ]),
      ),
    );
  }

  Widget _buildMatrixPreview() {
    final A = _readA();
    final b = _readB();
    final display = isAugmented ? List.generate(rows, (i) => List.generate(cols + 1, (j) => j < cols ? A[i][j] : b![i])) : A;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            children: List.generate(display.length, (i) {
              return Row(children: List.generate(display[i].length, (j) {
                final isResult = isAugmented && j == cols;
                return Container(
                  width: isResult ? 100 : 80,
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isResult ? Colors.blue.shade50 : Colors.white,
                    border: Border.all(color: Colors.black12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(display[i][j].toStringAsFixed(precision), textAlign: TextAlign.center),
                );
              }));
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(title: const Text('Matrix Solver'), backgroundColor: Colors.deepPurple),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _buildHeader(),
            const SizedBox(height: 12),
            _buildMatrixCard(),
            const SizedBox(height: 12),
            _buildSolutionCard(),
            const SizedBox(height: 24),
            Center(child: Text('© Kurnia_DRO & Fauzan Teza', style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}
