// lib/screens/steps_screen.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// StepsScreen (enhanced)
/// - Menampilkan snapshot matriks per langkah
/// - Mendeteksi operasi: swap, normalize (pivot -> 1), elimination (R_i <- R_i - f * R_p)
/// - Menampilkan rumus LaTeX + perhitungan element-by-element (numeric) untuk tiap baris yang berubah
class StepsScreen extends StatefulWidget {
  final List<List<List<double>>> snapshots;
  final List<String> descriptions;
  final List<double>? solution;
  final int precision;

  const StepsScreen({
    super.key,
    required this.snapshots,
    required this.descriptions,
    this.solution,
    this.precision = 4,
  });

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  late final PageController _pageController;
  int _index = 0;
  static const double EPS = 1e-9;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _fmt(double v) {
    if (v.abs() < EPS) return '0';
    return v.toStringAsFixed(widget.precision);
  }

  String _snapshotToCsv(List<List<double>> mat) {
    return mat.map((r) => r.map((v) => _fmt(v)).join(',')).join('\n');
  }

  String _exportAllStepsText() {
    final buf = StringBuffer();
    for (int i = 0; i < widget.snapshots.length; i++) {
      final desc = (i < widget.descriptions.length) ? widget.descriptions[i] : 'Langkah ${i + 1}';
      buf.writeln('--- Langkah ${i + 1} ---');
      buf.writeln(desc);
      buf.writeln();
      final mat = widget.snapshots[i];
      for (var r in mat) {
        buf.writeln(r.map((v) => _fmt(v)).join('\t'));
      }
      buf.writeln();
    }
    if (widget.solution != null && widget.solution!.isNotEmpty) {
      buf.writeln('=== Solusi ===');
      for (int i = 0; i < widget.solution!.length; i++) {
        buf.writeln('x${i + 1} = ${_fmt(widget.solution![i])}');
      }
    }
    return buf.toString();
  }

  Future<void> _copyCurrentCsv() async {
    if (widget.snapshots.isEmpty) return;
    final csv = _snapshotToCsv(widget.snapshots[_index]);
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Snapshot disalin (CSV)')));
  }

  Future<void> _copyAllSteps() async {
    final txt = _exportAllStepsText();
    await Clipboard.setData(ClipboardData(text: txt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Semua langkah disalin (text)')));
  }

  /// Analisis step between prev and curr, returning structured info
  Map<String, dynamic> _analyzeStep(List<List<double>> prev, List<List<double>> curr) {
    final n = prev.length;
    final m = prev.isNotEmpty ? prev[0].length : 0;
    final info = <String, dynamic>{'type': 'unknown', 'ops': <Map<String, dynamic>>[], 'text': ''};

    // 1) swap detection — check if two rows swapped exactly
    for (int i = 0; i < n; i++) {
      for (int j = i + 1; j < n; j++) {
        bool swapped = true;
        for (int c = 0; c < m; c++) {
          if ((prev[i][c] - curr[j][c]).abs() > 1e-8) { swapped = false; break; }
          if ((prev[j][c] - curr[i][c]).abs() > 1e-8) { /* continue */ }
        }
        if (swapped) {
          info['type'] = 'swap';
          info['ops'].add({'swap': [i, j]});
          info['text'] = 'Swap baris ${i + 1} dengan baris ${j + 1}';
          return info;
        }
      }
    }

    for (int r = 0; r < n; r++) {
      for (int c = 0; c < m; c++) {
        if ((curr[r][c] - 1.0).abs() < 1e-6 && prev[r][c].abs() > 1e-12) {
          final scale = curr[r][c] / prev[r][c];
          bool proportional = true;
          for (int j = 0; j < m; j++) {
            if ((curr[r][j] - prev[r][j] * scale).abs() > 1e-6) { proportional = false; break; }
          }
          if (proportional) {
            info['type'] = 'normalize';
            info['ops'].add({'normalize': {'row': r, 'pivotCol': c, 'pivotVal': prev[r][c], 'scale': scale}});
            info['text'] = 'Normalisasi baris ${r + 1} — bagi seluruh elemen dengan ${_fmt(prev[r][c])} sehingga pivot menjadi 1';
            return info;
          }
        }
      }
    }

    for (int p = 0; p < n; p++) {
      int pivotCol = -1;
      for (int c = 0; c < m; c++) {
        if ((curr[p][c] - 1.0).abs() < 1e-6) {
          pivotCol = c;
          break;
        }
      }
      if (pivotCol == -1) continue;

      for (int i = 0; i < n; i++) {
        if (i == p) continue;
        double? candidate;
        bool consistent = true;
        for (int j = 0; j < m; j++) {
          final pr = prev[i][j];
          final cur = curr[i][j];
          final pivotValCurr = curr[p][j];
          if (pivotValCurr.abs() < 1e-12) {
            if ((cur - pr).abs() > 1e-6) { consistent = false; break; }
            continue;
          }
          final cand = (pr - cur) / pivotValCurr;
          if (candidate == null) candidate = cand;
          else if ((candidate - cand).abs() > 1e-5) { consistent = false; break; }
        }
        if (!consistent || candidate == null) continue;
        final f = candidate;
        if (f.abs() < 1e-8) continue; // trivial
        info['type'] = 'elimination';
        info['ops'].add({'eliminate': {'targetRow': i, 'pivotRow': p, 'pivotCol': pivotCol, 'factor': f}});
      }
      if ((info['ops'] as List).isNotEmpty) {
        info['text'] = 'Eliminasi menggunakan baris ${p + 1} sebagai pivot.';
        return info;
      }
    }

    // fallback: mark rows that changed and show basic diff
    for (int i = 0; i < n; i++) {
      bool changed = false;
      for (int j = 0; j < m; j++) if ((prev[i][j] - curr[i][j]).abs() > 1e-8) { changed = true; break; }
      if (changed) {
        info['ops'].add({'rowChange': i});
      }
    }
    info['text'] = 'Perubahan baris terdeteksi (rincian numeric ditampilkan).';
    return info;
  }

  /// Build LaTeX block and numeric breakdown for a normalize operation
  Widget _buildNormalizeDetail(Map<String, dynamic> op, List<double> prevRow, List<double> currRow) {
    final row = op['row'] as int;
    final pivotCol = op['pivotCol'] as int;
    final pivotVal = op['pivotVal'] as double;
    final scale = op['scale'] as double;

    final buf = <Widget>[];
    buf.add(Text('Normalisasi baris ${row + 1} (pivot kolom ${pivotCol + 1})', style: const TextStyle(fontWeight: FontWeight.bold)));
    buf.add(const SizedBox(height: 8));
    // LaTeX summary
    final latex = r'R_' + '${row + 1}' + r' \leftarrow \frac{1}{' + _fmt(pivotVal) + r'} R_' + '${row + 1}';
    buf.add(Math.tex(latex, textStyle: const TextStyle(fontSize: 18)));
    buf.add(const SizedBox(height: 8));
    // Elementwise table: a' = a / pivotVal
    final rows = <TableRow>[];
    rows.add(TableRow(children: [const Padding(padding: EdgeInsets.all(6), child: Text('j')), const Padding(padding: EdgeInsets.all(6), child: Text('Rumus')), const Padding(padding: EdgeInsets.all(6), child: Text('Hasil'))]));
    for (int j = 0; j < prevRow.length; j++) {
      final a = prevRow[j];
      final res = currRow[j];
      final expr = r'\frac{' + _fmt(a) + '}{' + _fmt(pivotVal) + r'}';
      final calc = '${_fmt(a)} / ${_fmt(pivotVal)} = ${_fmt(res)}';
      rows.add(TableRow(children: [Padding(padding: const EdgeInsets.all(6), child: Text('${j + 1}')), Padding(padding: const EdgeInsets.all(6), child: Math.tex(expr, textStyle: const TextStyle(fontSize: 14))), Padding(padding: const EdgeInsets.all(6), child: Text(calc))]));
    }
    buf.add(Table(border: TableBorder.all(color: Colors.black12), children: rows));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: buf);
  }

  /// Build detail for an elimination op: show R_i <- R_i - f * R_p and elementwise numeric breakdown
  Widget _buildEliminationDetail(Map<String, dynamic> op, List<double> prevRow, List<double> currRow, List<double> pivotRowCurr) {
    final target = op['targetRow'] as int;
    final pivot = op['pivotRow'] as int;
    final factor = op['factor'] as double;

    final buf = <Widget>[];
    buf.add(Text('Eliminasi: R${target + 1} ← R${target + 1} - (${_fmt(factor)}) · R${pivot + 1}', style: const TextStyle(fontWeight: FontWeight.bold)));
    buf.add(const SizedBox(height: 8));
    // LaTeX operation
    final sign = factor >= 0 ? '-' : '+';
    final latex = r'R_' + '${target + 1}' + r' \leftarrow R_' + '${target + 1}' + ' ' + r'\ -\ ' + _fmt(factor) + r' \, R_' + '${pivot + 1}';
    buf.add(Math.tex(latex, textStyle: const TextStyle(fontSize: 18)));
    buf.add(const SizedBox(height: 8));

    // Elementwise breakdown: for each column j
    final rows = <TableRow>[];
    rows.add(TableRow(children: [const Padding(padding: EdgeInsets.all(6), child: Text('j')), const Padding(padding: EdgeInsets.all(6), child: Text('Rumus')), const Padding(padding: EdgeInsets.all(6), child: Text('Perhitungan'))]));
    for (int j = 0; j < prevRow.length; j++) {
      final a_ij = prevRow[j];
      final a_pj_curr = pivotRowCurr[j]; // pivot row values in current snapshot (should be already normalized when elimination done)
      final result = currRow[j];
      // formula: a'_ij = a_ij - factor * a_pj_curr
      final expr = r"a'_{${target + 1}${j + 1}} = " + _fmt(a_ij) + r' - (' + _fmt(factor) + r')\cdot(' + _fmt(a_pj_curr) + r')';
      final calc = '${_fmt(a_ij)} - (${_fmt(factor)}) * ${_fmt(a_pj_curr)} = ${_fmt(result)}';
      rows.add(TableRow(children: [Padding(padding: const EdgeInsets.all(6), child: Text('${j + 1}')), Padding(padding: const EdgeInsets.all(6), child: Math.tex(expr, textStyle: const TextStyle(fontSize: 14))), Padding(padding: const EdgeInsets.all(6), child: Text(calc))]));
    }
    buf.add(Table(border: TableBorder.all(color: Colors.black12), children: rows));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: buf);
  }

  /// Build UI for a single step's operation details
  Widget _buildOpDetails(Map<String, dynamic> analysis, List<List<double>> prev, List<List<double>> curr) {
    final type = analysis['type'] as String;
    final ops = (analysis['ops'] as List).cast<Map<String, dynamic>>();
    final widgets = <Widget>[];

    if (type == 'swap') {
      for (var op in ops) {
        final s = op['swap'] as List;
        widgets.add(Text('Swap baris ${s[0] + 1} ↔ ${s[1] + 1}', style: const TextStyle(fontWeight: FontWeight.bold)));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
    }

    if (type == 'normalize') {
      for (var op in ops) {
        final d = op['normalize'] as Map<String, dynamic>;
        final r = d['row'] as int;
        widgets.add(_buildNormalizeDetail(d, prev[r], curr[r]));
        widgets.add(const SizedBox(height: 12));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
    }

    if (type == 'elimination') {
      for (var op in ops) {
        final d = op['eliminate'] as Map<String, dynamic>;
        final t = d['targetRow'] as int;
        final p = d['pivotRow'] as int;
        widgets.add(_buildEliminationDetail(d, prev[t], curr[t], curr[p]));
        widgets.add(const SizedBox(height: 12));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
    }

    // fallback: show per-row diffs
    for (int i = 0; i < curr.length; i++) {
      bool changed = false;
      for (int j = 0; j < curr[i].length; j++) if ((prev[i][j] - curr[i][j]).abs() > 1e-8) { changed = true; break; }
      if (changed) {
        widgets.add(Text('Perubahan pada baris ${i + 1}:', style: const TextStyle(fontWeight: FontWeight.bold)));
        final rows = <TableRow>[];
        rows.add(const TableRow(children: [Padding(padding: EdgeInsets.all(6), child: Text('j')), Padding(padding: EdgeInsets.all(6), child: Text('Sebelum')), Padding(padding: EdgeInsets.all(6), child: Text('Sesudah'))]));
        for (int j = 0; j < curr[i].length; j++) {
          rows.add(TableRow(children: [Padding(padding: const EdgeInsets.all(6), child: Text('${j + 1}')), Padding(padding: const EdgeInsets.all(6), child: Text(_fmt(prev[i][j]))), Padding(padding: const EdgeInsets.all(6), child: Text(_fmt(curr[i][j])))]));
        }
        widgets.add(Table(border: TableBorder.all(color: Colors.black12), children: rows));
        widgets.add(const SizedBox(height: 12));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
  }

  Widget _buildMatrixView(List<List<double>> mat) {
    final rows = mat.length;
    final cols = mat.isNotEmpty ? mat[0].length : 0;
    final screenW = MediaQuery.of(context).size.width;
    final padding = 24.0;
    final maxAvailable = max(280.0, screenW - padding);
    final cellWidth = cols > 0 ? ((maxAvailable - 8 * cols) / cols).clamp(64.0, 140.0) : 80.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: List.generate(rows, (i) {
        return Row(children: List.generate(cols, (j) {
          final isRhs = cols > 0 && j == cols - 1;
          final val = mat[i][j];
          return Container(
            width: cellWidth,
            margin: const EdgeInsets.all(6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(color: isRhs ? Colors.blue.shade50 : Colors.white, border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(8)),
            child: Text(_fmt(val), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
          );
        }));
      })),
    );
  }

  Widget _buildPager() {
    if (widget.snapshots.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('Tidak ada langkah untuk ditampilkan.')));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        Expanded(child: Text((_index < widget.descriptions.length) ? widget.descriptions[_index] : 'Langkah ${_index + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
        IconButton(icon: const Icon(Icons.copy), tooltip: 'Salin langkah ini', onPressed: () async { final csv = _snapshotToCsv(widget.snapshots[_index]); await Clipboard.setData(ClipboardData(text: csv)); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Snapshot disalin'))); }),
      ])),
      const SizedBox(height: 12),
      SizedBox(height: min(420, MediaQuery.of(context).size.height * 0.56), child: PageView.builder(controller: _pageController, itemCount: widget.snapshots.length, onPageChanged: (p) => setState(() => _index = p), itemBuilder: (ctx, p) {
        final mat = widget.snapshots[p];
        return Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _buildMatrixView(mat));
      })),
      const SizedBox(height: 8),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left), tooltip: 'Prev', onPressed: _index > 0 ? () => _pageController.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.ease) : null),
        Expanded(child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 6), child: Slider(value: _index.toDouble(), min: 0, max: (widget.snapshots.length - 1).toDouble(), divisions: max(1, widget.snapshots.length - 1), onChanged: (v) { final iv = v.round(); _pageController.jumpToPage(iv); setState(() => _index = iv); }))),
        IconButton(icon: const Icon(Icons.chevron_right), tooltip: 'Next', onPressed: _index < widget.snapshots.length - 1 ? () => _pageController.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.ease) : null),
      ])),
      const SizedBox(height: 6),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('Langkah ${_index + 1} dari ${widget.snapshots.length}', style: const TextStyle(color: Colors.black54))),
      const SizedBox(height: 12),
      // Operation detail
      Builder(builder: (ctx) {
        if (_index == 0) {
          return Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Matriks awal', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 6), Text((widget.descriptions.isNotEmpty && widget.descriptions.length > 0) ? widget.descriptions[0] : '')]));
        }
        final prev = widget.snapshots[_index - 1];
        final curr = widget.snapshots[_index];
        final analysis = _analyzeStep(prev, curr);
        return Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((analysis['text'] as String), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          _buildOpDetails(analysis, prev, curr),
        ]));
      }),
    ]);
  }

  Widget _buildSolutionSummary() {
    if (widget.solution == null || widget.solution!.isEmpty) return const SizedBox.shrink();
    return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), elevation: 1, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Ringkasan solusi', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Wrap(spacing: 12, children: List.generate(widget.solution!.length, (i) => Chip(backgroundColor: Colors.green.shade50, label: Text('x${i + 1} = ${_fmt(widget.solution![i])}')))),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    final title = 'Langkah Penyelesaian';
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(tooltip: 'Salin snapshot saat ini (CSV)', icon: const Icon(Icons.copy_all), onPressed: widget.snapshots.isNotEmpty ? _copyCurrentCsv : null),
          IconButton(tooltip: 'Salin semua langkah (teks)', icon: const Icon(Icons.file_copy_outlined), onPressed: widget.snapshots.isNotEmpty ? _copyAllSteps : null),
          IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
        ],
      ),
      body: Column(children: [
        const SizedBox(height: 12),
        Expanded(
          child: widget.snapshots.isEmpty
              ? const Center(child: Text('Tidak ada langkah untuk ditampilkan.'))
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _buildPager(),
                    const SizedBox(height: 12),
                    _buildSolutionSummary(),
                    const SizedBox(height: 12),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(10.0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Preview CSV (snapshot saat ini):', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      SelectableText(_snapshotToCsv(widget.snapshots[_index])),
                    ])))),
                    const SizedBox(height: 24),
                  ]),
                ),
        ),
      ]),
      bottomNavigationBar: widget.snapshots.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  ElevatedButton.icon(onPressed: _index > 0 ? () => _pageController.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.ease) : null, icon: const Icon(Icons.chevron_left), label: const Text('Prev')),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(onPressed: _index < widget.snapshots.length - 1 ? () => _pageController.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.ease) : null, icon: const Icon(Icons.chevron_right), label: const Text('Next')),
                  const Spacer(),
                  OutlinedButton.icon(onPressed: () async { await Clipboard.setData(ClipboardData(text: _snapshotToCsv(widget.snapshots[_index]))); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV langkah saat ini disalin'))); }, icon: const Icon(Icons.download), label: const Text('Copy CSV')),
                  const SizedBox(width: 8),
                  FilledButton.icon(onPressed: () { final all = _exportAllStepsText(); Clipboard.setData(ClipboardData(text: all)); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Semua langkah disalin'))); }, icon: const Icon(Icons.share), label: const Text('Copy All')),
                ]),
              ),
            ),
    );
  }
}
