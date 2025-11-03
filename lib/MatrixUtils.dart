import 'dart:math';

class LUResult {
  final List<List<double>> L;
  final List<List<double>> U;
  final List<int> pivot;
  final int pivotSign;
  LUResult(this.L, this.U, this.pivot, this.pivotSign);
}

class MatrixOps {
  static const double eps = 1e-12;

  static bool isSquare(List<List<double>> A) => A.isNotEmpty && A.length == A[0].length;

  static List<List<double>> clone(List<List<double>> A) => A.map((r) => List<double>.from(r)).toList();

  static double _infNorm(List<List<double>> A) {
    double maxRow = 0;
    for (var r in A) {
      final s = r.map((e) => e.abs()).fold(0.0, (a, b) => a + b);
      if (s > maxRow) maxRow = s;
    }
    return maxRow;
  }

  // Basic
  static List<List<double>> transpose(List<List<double>> A) {
    final r = A.length;
    final c = A[0].length;
    final T = List.generate(c, (_) => List.filled(r, 0.0));
    for (int i = 0; i < r; i++) for (int j = 0; j < c; j++) T[j][i] = A[i][j];
    return T;
  }

  // LU pivot parsial
  static LUResult? luDecomposition(List<List<double>> A) {
    if (!isSquare(A)) return null;
    final n = A.length;
    final mat = clone(A);
    final pivot = List<int>.generate(n, (i) => i);
    int pivotSign = 1;

    for (int k = 0; k < n; k++) {
      int maxRow = k;
      double maxAbs = mat[k][k].abs();
      for (int i = k + 1; i < n; i++) {
        if (mat[i][k].abs() > maxAbs) {
          maxAbs = mat[i][k].abs();
          maxRow = i;
        }
      }
      if (maxRow != k) {
        final tmp = mat[k];
        mat[k] = mat[maxRow];
        mat[maxRow] = tmp;
        final t = pivot[k];
        pivot[k] = pivot[maxRow];
        pivot[maxRow] = t;
        pivotSign = -pivotSign;
      }

      if (mat[k][k].abs() > eps) {
        for (int i = k + 1; i < n; i++) {
          mat[i][k] /= mat[k][k];
          final mult = mat[i][k];
          for (int j = k + 1; j < n; j++) {
            mat[i][j] -= mult * mat[k][j];
          }
        }
      } else {
        // pivot ~ 0 -> continue (singular or near singular)
        for (int i = k + 1; i < n; i++) mat[i][k] = 0.0;
      }
    }

    final L = List.generate(n, (_) => List.filled(n, 0.0));
    final U = List.generate(n, (_) => List.filled(n, 0.0));
    for (int i = 0; i < n; i++) {
      for (int j = 0; j < n; j++) {
        if (i > j) L[i][j] = mat[i][j];
        else if (i == j) {
          L[i][j] = 1.0;
          U[i][j] = mat[i][j];
        } else {
          U[i][j] = mat[i][j];
        }
      }
    }

    return LUResult(L, U, pivot, pivotSign);
  }

  static List<double>? solveWithLU(LUResult lu, List<double> b) {
    final n = lu.U.length;
    if (b.length != n) return null;
    final pb = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) pb[i] = b[lu.pivot[i]];

    // forward
    final y = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) {
      double s = pb[i];
      for (int j = 0; j < i; j++) s -= lu.L[i][j] * y[j];
      y[i] = s;
    }

    // backward
    final x = List<double>.filled(n, 0.0);
    for (int i = n - 1; i >= 0; i--) {
      double s = y[i];
      for (int j = i + 1; j < n; j++) s -= lu.U[i][j] * x[j];
      final diag = lu.U[i][i];
      if (diag.abs() < eps) return null;
      x[i] = s / diag;
    }
    return x;
  }

  static List<List<double>>? inverse(List<List<double>> A) {
    if (!isSquare(A)) return null;
    final n = A.length;
    final luRes = luDecomposition(A);
    if (luRes == null) return null;
    for (int i = 0; i < n; i++) if (luRes.U[i][i].abs() < eps) return null;
    final inv = List.generate(n, (_) => List.filled(n, 0.0));
    for (int col = 0; col < n; col++) {
      final e = List<double>.filled(n, 0.0);
      e[col] = 1.0;
      final x = solveWithLU(luRes, e);
      if (x == null) return null;
      for (int r = 0; r < n; r++) inv[r][col] = x[r];
    }
    return inv;
  }

  static double determinant(List<List<double>> A) {
    if (!isSquare(A)) throw ArgumentError('Determinant only for square matrices');
    final lu = luDecomposition(A);
    if (lu == null) return 0.0;
    double det = lu.pivotSign.toDouble();
    for (int i = 0; i < lu.U.length; i++) det *= lu.U[i][i];
    if (det.abs() < 1e-14) return 0.0;
    return det;
  }

  static List<List<double>> adjugate(List<List<double>> A) {
    if (!isSquare(A)) throw ArgumentError('Adjugate only for square matrices');
    final n = A.length;
    if (n == 1) return [
      [1.0]
    ];
    final cof = List.generate(n, (_) => List.filled(n, 0.0));
    for (int i = 0; i < n; i++) {
      for (int j = 0; j < n; j++) {
        final minor = _minor(A, i, j);
        final detMinor = determinant(minor);
        cof[i][j] = (((i + j) % 2 == 0) ? 1.0 : -1.0) * detMinor;
      }
    }
    return transpose(cof);
  }

  static List<List<double>> _minor(List<List<double>> A, int row, int col) {
    final n = A.length;
    final M = <List<double>>[];
    for (int i = 0; i < n; i++) {
      if (i == row) continue;
      final r = <double>[];
      for (int j = 0; j < n; j++) {
        if (j == col) continue;
        r.add(A[i][j]);
      }
      M.add(r);
    }
    return M;
  }

  static Map<String, dynamic> rrefWithSteps(List<List<double>> matrix, {bool hasRHS = true}) {
    final n = matrix.length;
    final m = matrix.isNotEmpty ? matrix[0].length : 0;
    if (n == 0 || m == 0) {
      return {'snapshots': <List<List<double>>>[], 'descriptions': <String>[], 'rref': matrix};
    }

    final varCols = hasRHS ? (m - 1) : m;
    final mat = clone(matrix);
    final snapshots = <List<List<double>>>[];
    final descs = <String>[];

    void record(String desc) {
      snapshots.add(clone(mat));
      descs.add(desc);
    }

    record('Matriks awal');

    int row = 0;
    for (int col = 0; col < varCols && row < n; col++) {
      int sel = row;
      double maxAbs = mat[sel][col].abs();
      for (int i = row + 1; i < n; i++) {
        if (mat[i][col].abs() > maxAbs) {
          maxAbs = mat[i][col].abs();
          sel = i;
        }
      }
      if (maxAbs < eps) continue;
      if (sel != row) {
        final tmp = mat[row];
        mat[row] = mat[sel];
        mat[sel] = tmp;
        record('Swap baris $row dan $sel');
      }

      final pivotVal = mat[row][col];
      if (pivotVal.abs() > eps) {
        for (int j = col; j < m; j++) mat[row][j] /= pivotVal;
        record('Normalisasi baris $row (pivot kolom $col menjadi 1)');
      }

      for (int i = 0; i < n; i++) {
        if (i == row) continue;
        final factor = mat[i][col];
        if (factor.abs() < eps) continue;
        for (int j = col; j < m; j++) mat[i][j] -= factor * mat[row][j];
        record('Eliminasi baris $i menggunakan baris $row');
      }
      row++;
    }

    return {'snapshots': snapshots, 'descriptions': descs, 'rref': mat};
  }

  // Dekomposisi LU
  static Map<String, dynamic>? luWithSteps(List<List<double>> A) {
    if (!isSquare(A)) return null;
    final n = A.length;
    final mat = clone(A);
    final pivot = List<int>.generate(n, (i) => i);
    int pivotSign = 1;
    final steps = <String>[];

    void recordMatrix(String desc) {
      steps.add(desc + '\n' + mat.map((r) => r.map((v) => v.toStringAsFixed(8)).join('\t')).join('\n'));
    }

    recordMatrix('Matriks awal');

    for (int k = 0; k < n; k++) {
      int maxRow = k;
      double maxAbs = mat[k][k].abs();
      for (int i = k + 1; i < n; i++) {
        if (mat[i][k].abs() > maxAbs) {
          maxAbs = mat[i][k].abs();
          maxRow = i;
        }
      }
      steps.add('Pivot kolom $k: max abs = ${maxAbs.toStringAsExponential(6)} pada baris $maxRow');
      if (maxRow != k) {
        final tmp = mat[k];
        mat[k] = mat[maxRow];
        mat[maxRow] = tmp;
        final t = pivot[k];
        pivot[k] = pivot[maxRow];
        pivot[maxRow] = t;
        pivotSign = -pivotSign;
        steps.add('Swap baris $k <-> $maxRow');
        recordMatrix('Setelah swap');
      }
      final pivotVal = mat[k][k];
      steps.add('Pivot dipilih: ${pivotVal.toStringAsExponential(6)}');
      for (int i = k + 1; i < n; i++) {
        double mult = 0;
        if (pivotVal.abs() > eps) {
          mat[i][k] /= pivotVal;
          mult = mat[i][k];
        }
        steps.add('Multiplier untuk baris $i: ${mult.toStringAsFixed(8)}');
        for (int j = k + 1; j < n; j++) {
          mat[i][j] -= mult * mat[k][j];
        }
        recordMatrix('Setelah eliminasi baris $i');
      }
    }

    final L = List.generate(n, (_) => List.filled(n, 0.0));
    final U = List.generate(n, (_) => List.filled(n, 0.0));
    for (int i = 0; i < n; i++) {
      for (int j = 0; j < n; j++) {
        if (i > j) L[i][j] = mat[i][j];
        else if (i == j) {
          L[i][j] = 1.0;
          U[i][j] = mat[i][j];
        } else {
          U[i][j] = mat[i][j];
        }
      }
    }

    steps.add('Dekomposisi selesai. Ekstrak L dan U.');
    steps.add('L:\n' + L.map((r) => r.map((v) => v.toStringAsFixed(8)).join('\t')).join('\n'));
    steps.add('U:\n' + U.map((r) => r.map((v) => v.toStringAsFixed(8)).join('\t')).join('\n'));
    steps.add('Pivot vector: ${pivot.toString()}');

    return {'L': L, 'U': U, 'pivot': pivot, 'pivotSign': pivotSign, 'decompositionSteps': steps};
  }

  static Map<String, dynamic> luSolveToStringSteps(List<List<double>> A, List<double> b) {
    final n = A.length;
    if (!isSquare(A) || b.length != n) {
      return {'solution': null, 'decompositionSteps': ['A harus persegi dan ukuran b harus sesuai'], 'forwardSteps': <String>[], 'backwardSteps': <String>[]};
    }
    final decomp = luWithSteps(A);
    if (decomp == null) return {'solution': null, 'decompositionSteps': ['Gagal dekomposisi'], 'forwardSteps': <String>[], 'backwardSteps': <String>[]};
    final L = decomp['L'] as List<List<double>>;
    final U = decomp['U'] as List<List<double>>;
    final pivot = decomp['pivot'] as List<int>;
    final decompSteps = List<String>.from(decomp['decompositionSteps'] as List<dynamic>);

    final forward = <String>[];
    final backward = <String>[];

    final pb = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) pb[i] = b[pivot[i]];
    forward.add('Apply pivot to b: ${pb.map((v) => v.toStringAsFixed(8)).toList()}');

    final y = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) {
      double s = pb[i];
      var detail = 'y[$i] = pb[$i]';
      for (int j = 0; j < i; j++) {
        s -= L[i][j] * y[j];
        detail += ' - L[$i][$j]*y[$j]';
      }
      y[i] = s;
      forward.add('$detail = ${y[i].toStringAsFixed(12)}');
    }

    final x = List<double>.filled(n, 0.0);
    for (int i = n - 1; i >= 0; i--) {
      double s = y[i];
      var detail = 'x[$i] = (y[$i]';
      for (int j = i + 1; j < n; j++) {
        s -= U[i][j] * x[j];
        detail += ' - U[$i][$j]*x[$j]';
      }
      final diag = U[i][i];
      if (diag.abs() < eps) {
        backward.add('Diagonal U[$i][$i] ~ 0 -> singular');
        return {'solution': null, 'decompositionSteps': decompSteps, 'forwardSteps': forward, 'backwardSteps': backward};
      }
      x[i] = s / diag;
      backward.add('$detail) / ${diag.toStringAsFixed(12)} = ${x[i].toStringAsFixed(12)}');
    }

    return {'solution': x, 'decompositionSteps': decompSteps, 'forwardSteps': forward, 'backwardSteps': backward};
  }

  static double? conditionEstimate(List<List<double>> A) {
    if (!isSquare(A)) return null;
    final inv = inverse(A);
    if (inv == null) return null;
    return _infNorm(A) * _infNorm(inv);
  }
}
