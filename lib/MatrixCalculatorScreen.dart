import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';

import 'MatrixUtils.dart';
import 'steps_screen.dart';

class MatrixCalculatorScreen extends StatefulWidget {
  const MatrixCalculatorScreen({super.key});

  @override
  State<MatrixCalculatorScreen> createState() => _MatrixCalculatorScreenState();
}

class _MatrixCalculatorScreenState extends State<MatrixCalculatorScreen> {
  // ukuran matriks
  int rows = 3;
  int cols = 3;
  static const int maxDim = 10;
  static const int minDim = 1;

  bool isAugmented = true; // [A | b]
  int precision = 4;

  // controllers per cell
  late List<List<TextEditingController>> controllers;

  // langkah OBE (snapshots + descriptions) yang dihasilkan setelah hitung
  List<List<List<double>>> obeSnapshots = [];
  List<String> obeDescriptions = [];

  // solusi akhir (jika solusi tunggal)
  List<double> solution = [];
  String lastOperationLabel = '';

  static const double EPS = 1e-9;
  bool hasComputed = false;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  @override
  void dispose() {
    for (var row in controllers) {
      for (var c in row) {
        try {
          c.dispose();
        } catch (_) {}
      }
    }
    super.dispose();
  }

  int get currentColumns => cols + (isAugmented ? 1 : 0);

  void _initControllers() {
    controllers = List.generate(rows, (_) => List.generate(currentColumns, (_) => TextEditingController(text: '0')));
  }

  Future<bool> _confirmIfComputed() async {
    if (!hasComputed) return true;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: const Text('Perubahan ini akan menghapus hasil yang telah dihitung. Lanjutkan?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Lanjut')),
        ],
      ),
    );
    return res ?? false;
  }

  Future<void> _resize(int newRows, int newCols) async {
    if (newRows < minDim || newCols < minDim || newRows > maxDim || newCols > maxDim) return;
    final proceed = await _confirmIfComputed();
    if (!proceed) return;

    final oldR = controllers.length;
    final oldC = controllers.isNotEmpty ? controllers[0].length : 0;
    final newC = newCols + (isAugmented ? 1 : 0);

    final next = List.generate(newRows, (i) => List.generate(newC, (j) => TextEditingController(text: '0')));
    for (int i = 0; i < min(newRows, oldR); i++) {
      for (int j = 0; j < min(newC, oldC); j++) {
        next[i][j].text = controllers[i][j].text;
      }
    }

    for (int i = 0; i < oldR; i++) {
      for (int j = 0; j < oldC; j++) {
        if (i >= newRows || j >= newC) {
          try {
            controllers[i][j].dispose();
          } catch (_) {}
        }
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
      hasComputed = false;
    });
  }

  Future<void> _toggleAugmented(bool wantAugmented) async {
    if (wantAugmented == isAugmented) return;
    final proceed = await _confirmIfComputed();
    if (!proceed) return;

    final oldCols = currentColumns;
    final newCols = cols + (wantAugmented ? 1 : 0);
    final next = List.generate(rows, (i) => List.generate(newCols, (j) => TextEditingController(text: '0')));
    for (int i = 0; i < rows; i++) {
      for (int j = 0; j < min(oldCols, newCols); j++) {
        next[i][j].text = controllers[i][j].text;
      }
    }

    for (var r in controllers) for (var c in r) try { c.dispose(); } catch (_) {}

    setState(() {
      isAugmented = wantAugmented;
      controllers = next;
      solution = [];
      lastOperationLabel = '';
      obeSnapshots.clear();
      obeDescriptions.clear();
      hasComputed = false;
    });
  }

  double _parseCell(String text) {
    final t = text.trim();
    if (t.isEmpty) return 0.0;
    if (t.contains('/')) {
      final parts = t.split('/');
      if (parts.length == 2) {
        final a = double.tryParse(parts[0].trim().replaceAll(',', '.'));
        final b = double.tryParse(parts[1].trim().replaceAll(',', '.'));
        if (a != null && b != null && b.abs() > 0) return a / b;
      }
    }
    return double.tryParse(t.replaceAll(',', '.')) ?? 0.0;
  }

  List<List<double>> _readA() => List.generate(rows, (i) => List.generate(cols, (j) => _parseCell(controllers[i][j].text)));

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
    solution = [];
    lastOperationLabel = '';

    final A = _readA();
    final b = _readB();

    if (isAugmented) {
      final aug = List.generate(rows, (i) => List.generate(cols + 1, (j) => j < cols ? A[i][j] : b![i]));
      final res = MatrixOps.rrefWithSteps(aug, hasRHS: true);
      final rawSnapshots = res['snapshots'];
      final rawDescs = res['descriptions'];
      final rref = (res['rref'] as List).map((r) => (r as List).map((v) => (v as num).toDouble()).toList()).toList();

      if (rawSnapshots is List) {
        for (int s = 0; s < rawSnapshots.length; s++) {
          final snapRaw = rawSnapshots[s];
          final snap = <List<double>>[];
          if (snapRaw is List) {
            for (var row in snapRaw) {
              if (row is List) snap.add(row.map((v) => (v as num).toDouble()).toList());
            }
          }
          final desc = (rawDescs is List && s < rawDescs.length) ? rawDescs[s].toString() : 'Langkah ${s + 1}';
          _recordOBE(snap, desc);
        }
      }

      // cek inconsistent: baris semua nol koefisien tapi RHS != 0
      bool inconsistent = false;
      for (int i = 0; i < rows; i++) {
        bool allZero = true;
        for (int j = 0; j < cols; j++) {
          if (rref[i][j].abs() > EPS) { allZero = false; break; }
        }
        if (allZero && rref[i][cols].abs() > EPS) { inconsistent = true; break; }
      }

      if (inconsistent) {
        setState(() {
          solution = [];
          lastOperationLabel = 'Sistem tidak konsisten (tidak ada solusi)';
          hasComputed = true;
        });
        return;
      }

      // deteksi pivot per kolom
      final sol = List<double>.filled(cols, double.nan);
      bool unique = true;
      for (int c = 0; c < cols; c++) {
        int prow = -1;
        for (int i = 0; i < rows; i++) {
          if ((rref[i][c] - 1.0).abs() < EPS) {
            bool onlyPivot = true;
            for (int cc = 0; cc < cols; cc++) {
              if (cc != c && rref[i][cc].abs() > EPS) { onlyPivot = false; break; }
            }
            if (onlyPivot) { prow = i; break; }
          }
        }
        if (prow == -1) { unique = false; break; }
        sol[c] = rref[prow][cols];
      }

      setState(() {
        solution = unique ? sol : [];
        lastOperationLabel = unique ? 'Solusi tunggal' : 'Solusi parametrik / banyak solusi';
        hasComputed = true;
      });
    } else {
      _recordOBE(A, 'Matriks A (mode normal)');
      setState(() {
        solution = [];
        lastOperationLabel = 'Mode A-only (tanpa b). Aktifkan [A | b] untuk menyelesaikan sistem.';
        hasComputed = false;
      });
    }
  }

  void _onCalculate() {
    try {
      _computeRREFAndSolution();
      if (obeSnapshots.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StepsScreen(
              snapshots: obeSnapshots,
              descriptions: obeDescriptions,
              solution: solution.isNotEmpty ? solution : null,
              precision: precision,
            ),
          ),
        );
      } else {
        _showSnack(lastOperationLabel.isNotEmpty ? lastOperationLabel : 'Tidak ada langkah.');
      }
    } catch (e) {
      _showSnack('Error saat menghitung: ${e.toString()}');
    }
  }

  void _clearAll() {
    for (var r in controllers) for (var c in r) c.text = '0';
    setState(() {
      solution = [];
      lastOperationLabel = '';
      obeSnapshots.clear();
      obeDescriptions.clear();
      hasComputed = false;
    });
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
      for (int i = 0; i < r; i++) for (int j = 0; j < c; j++) controllers[i][j].text = example[i][j].toString();
    });
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _doQuickOp(String op) {
    final matrixA = _readA();
    if (op == 'transpose') {
      final res = MatrixOps.transpose(matrixA);
      // show preview dialog
      showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('Transpose'), content: SingleChildScrollView(child: Text(MatrixOps.prettyPrint(res))), actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))]));
    } else if (op == 'det') {
      if (!MatrixOps.isSquare(matrixA)) { _showSnack('Determinant hanya untuk matriks persegi'); return; }
      final det = MatrixOps.determinant(matrixA);
      _showSnack('Determinant = ${det.toStringAsPrecision(6)}');
    } else if (op == 'inverse2') {
      try {
        final inv = MatrixOps.inverse2x2(matrixA);
        if (inv == null) _showSnack('Inverse gagal (singular atau bukan 2×2).');
        else {
          showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('Inverse 2×2'), content: Column(mainAxisSize: MainAxisSize.min, children: inv.map((row) => Text(row.map((v) => v.toStringAsFixed(6)).join('  '))).toList()), actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))]));
        }
      } catch (e) {
        _showSnack('Error inverse: ${e.toString()}');
      }
    }
  }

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
                  const TabBar(tabs: [Tab(text: 'Dekomposisi'), Tab(text: 'Forward'), Tab(text: 'Backward'), Tab(text: 'Solusi')]),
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
                                    Wrap(spacing: 10, children: List.generate(sol.length, (i) => Chip(label: Text('x${i + 1} = ${sol[i].toStringAsFixed(precision)}')))),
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
      itemBuilder: (context, idx) => Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(10.0), child: SelectableText(steps[idx]))),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(child: Text('Matrix Solver', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold))),
        IconButton(onPressed: _showAbout, icon: const Icon(Icons.info_outline), tooltip: 'Tentang aplikasi'),
      ],
    );
  }

  void _showAbout() {
    showAboutDialog(context: context, applicationName: 'Matrix Solver', applicationVersion: '1.0', children: const [Text('Kalkulator Matriks — untuk pembelajaran.')]);
  }

  // Responsif matrix input
  Widget _buildMatrixInputCard(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final totalCols = currentColumns;
    final cellMinWidth = 72.0;
    final available = max(width - 32.0, totalCols * cellMinWidth);
    final cellWidth = (available / totalCols).clamp(64.0, 140.0);

    final headerControls = Row(
      children: [
        _compactNumberControl(label: 'Rows', value: rows, onDec: () => _resize(rows - 1, cols), onInc: () => _resize(rows + 1, cols)),
        const SizedBox(width: 12),
        _compactNumberControl(label: 'Cols', value: cols, onDec: () => _resize(rows, cols - 1), onInc: () => _resize(rows, cols + 1)),
        const SizedBox(width: 12),
        ToggleButtons(
          isSelected: [!isAugmented, isAugmented],
          onPressed: (index) => _toggleAugmented(index == 1),
          children: const [Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('A')), Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('[A | b]'))],
        ),
        const Spacer(),
        IconButton(onPressed: _fillExample, icon: const Icon(Icons.lightbulb_outline), tooltip: 'Isi contoh'),
        IconButton(onPressed: _clearAll, icon: const Icon(Icons.refresh), tooltip: 'Reset semua'),
      ],
    );

    final rowsWidgets = List<Widget>.generate(rows, (i) {
      return Row(
        children: List.generate(totalCols, (j) {
          final controller = controllers[i][j];
          final isResultCol = isAugmented && j == cols;
          return Container(
            width: cellWidth,
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: TextFormField(
              controller: controller,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: isResultCol ? Colors.blue.shade50 : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              keyboardType: TextInputType.text,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9\.,/iI+\s()]+'))],
            ),
          );
        }),
      );
    });

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          headerControls,
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: List.generate(totalCols, (j) {
                  final label = j < cols ? 'x${j + 1}' : (isAugmented ? 'b' : '');
                  return Container(
                    width: cellWidth,
                    margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  );
                })),
                const SizedBox(height: 6),
                ...rowsWidgets
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(onPressed: _onCalculate, icon: const Icon(Icons.calculate), label: const Text('HITUNG'), style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14))),
              OutlinedButton.icon(onPressed: _clearAll, icon: const Icon(Icons.clear_all), label: const Text('Reset'), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14))),
              FilledButton.icon(onPressed: _fillExample, icon: const Icon(Icons.lightbulb), label: const Text('Contoh'), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14))),
              PopupMenuButton<String>(
                tooltip: 'Lainnya',
                itemBuilder: (ctx) => [
                  const PopupMenuItem(value: 'transpose', child: Text('Transpose')),
                  const PopupMenuItem(value: 'det', child: Text('Determinant')),
                  const PopupMenuItem(value: 'inverse2', child: Text('Inverse 2x2')),
                  const PopupMenuItem(value: 'lu', child: Text('Langkah LU')),
                ],
                onSelected: (v) {
                  if (v == 'transpose') _doQuickOp('transpose');
                  else if (v == 'det') _doQuickOp('det');
                  else if (v == 'inverse2') _doQuickOp('inverse2');
                  else if (v == 'lu') _onShowLUSteps();
                },
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: Colors.grey.shade100), child: Row(mainAxisSize: MainAxisSize.min, children: const [Icon(Icons.more_vert), SizedBox(width: 6), Text('Lainnya')])),
              ),
            ],
          )
        ]),
      ),
    );
  }

  Widget _compactNumberControl({required String label, required int value, required VoidCallback onDec, required VoidCallback onInc}) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
      IconButton(onPressed: onDec, icon: const Icon(Icons.remove_circle_outline), tooltip: 'Kurangi $label'),
      Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
      IconButton(onPressed: onInc, icon: const Icon(Icons.add_circle_outline), tooltip: 'Tambah $label'),
    ]);
  }

  Widget? _buildFAB() {
    if (obeSnapshots.isEmpty) return null;
    return FloatingActionButton.extended(
      onPressed: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => StepsScreen(snapshots: obeSnapshots, descriptions: obeDescriptions, solution: solution.isNotEmpty ? solution : null, precision: precision)));
      },
      icon: const Icon(Icons.playlist_play),
      label: const Text('Lihat Langkah'),
    );
  }

  Widget _buildSolutionCard(BoxConstraints constraints) {
    final isSquare = MatrixOps.isSquare(_readA());
    final width = constraints.maxWidth;
    final compact = width < 380;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.layers_outlined, color: Colors.deepPurple),
            const SizedBox(width: 8),
            Expanded(child: Text('Hasil & Langkah', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.deepPurple, fontWeight: FontWeight.w700))),
            IconButton(onPressed: () => setState(() => precision = precision == 4 ? 2 : 4), icon: const Icon(Icons.speed), tooltip: 'Toggle presisi'),
          ]),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.deepPurple.shade50, borderRadius: BorderRadius.circular(8)),
            child: solution.isEmpty
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(isAugmented ? 'Hasil Akhir: belum ada solusi tunggal' : 'Mode A-only — tidak ada solusi tanpa b', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 6), Text(lastOperationLabel, style: const TextStyle(color: Colors.black54))])
                : Wrap(spacing: 12, runSpacing: 8, children: List.generate(solution.length, (i) {
                    return Container(width: compact ? (width - 80) / 2 : 160, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]), child: Column(children: [Text('x${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple)), const SizedBox(height: 8), SelectableText(solution[i].toStringAsFixed(precision), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.green))]));
                  })),
          
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: obeSnapshots.isNotEmpty
                    ? () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StepsScreen(
                              snapshots: obeSnapshots,
                              descriptions: obeDescriptions,
                              solution: solution.isNotEmpty ? solution : null,
                              precision: precision,
                            ),
                          ),
                        );
                      }
                    : null,
                icon: const Icon(Icons.playlist_play),
                label: const Text('Lihat Langkah OBE'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: isSquare ? _onShowLUSteps : null,
                icon: const Icon(Icons.account_tree_outlined),
                label: const Text('Langkah LU'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: solution.isNotEmpty
                    ? () {
                        final csv = solution.map((v) => v.toStringAsFixed(precision)).join(',');
                        Clipboard.setData(ClipboardData(text: csv));
                        _showSnack('Hasil disalin ke clipboard');
                      }
                    : null,
                icon: const Icon(Icons.copy),
                label: const Text('Copy Hasil'),
              ),
              const Spacer(),
              DropdownButton<int>(
                value: precision,
                items: [0, 2, 4, 6]
                    .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                    .toList(),
                onChanged: (v) => setState(() => precision = v ?? precision),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () {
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
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Determinant: ${det.toStringAsPrecision(6)}'),
                          const SizedBox(height: 8),
                          Text('Condition estimate: ${cond != null ? cond.toStringAsFixed(4) : 'tidak tersedia'}'),
                          const SizedBox(height: 8),
                          Text(det.abs() < 1e-12
                              ? 'Matriks kemungkinan singular atau hampir singular.'
                              : 'Matriks terlihat invertible.'),
                        ],
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.analytics_outlined),
                label: const Text('Analisis A'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildMatrixPreview(width: constraints.maxWidth),
        ]),
      )
    );
  }


  Map<String, dynamic>? _getAandbIfSquare() {
    final A = _readA();
    if (!MatrixOps.isSquare(A)) return null;
    return {'A': A, 'b': _readB()};
  }

  Widget _buildMatrixPreview({required double width}) {
    final A = _readA();
    final b = _readB();
    final display = isAugmented ? List.generate(rows, (i) => List.generate(cols + 1, (j) => j < cols ? A[i][j] : b![i])) : A;
    final cellW = (width / (display.isNotEmpty ? display[0].length + 1 : 4)).clamp(64.0, 120.0);
    return Card(elevation: 1, child: Padding(padding: const EdgeInsets.all(10), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Column(children: List.generate(display.length, (i) {
      return Row(children: List.generate(display[i].length, (j) {
        final isResult = isAugmented && j == cols;
        return Container(width: isResult ? cellW + 20 : cellW, margin: const EdgeInsets.all(6), padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: isResult ? Colors.blue.shade50 : Colors.white, border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(6)), child: Text(display[i][j].toStringAsFixed(precision), textAlign: TextAlign.center));
      }));
    })))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Matrix Solver'), backgroundColor: Colors.deepPurple, centerTitle: false, actions: [IconButton(onPressed: _showAbout, icon: const Icon(Icons.help_outline), tooltip: 'Bantuan')]),
      floatingActionButton: _buildFAB(),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final narrow = maxW < 600;
          final padding = EdgeInsets.symmetric(horizontal: narrow ? 12 : 24, vertical: narrow ? 12 : 20);
          return SingleChildScrollView(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _buildHeader(),
              const SizedBox(height: 12),
              _buildMatrixInputCard(constraints),
              const SizedBox(height: 12),
              _buildSolutionCard(constraints),
              const SizedBox(height: 24),
              Center(child: Text('© Kurnia_DRO & Fauzan Teza', style: Theme.of(context).textTheme.bodySmall)),
              const SizedBox(height: 24),
            ]),
          );
        }),
      ),
    );
  }
}
