import '../data/models.dart';

/// Cấu trúc đề thi của một hạng trong một giai đoạn.
class ExamRules {
  const ExamRules({
    required this.total,
    required this.minutes,
    required this.passMark,
    required this.distribution,
    required this.criticalCount,
    required this.officialDistribution,
  });

  final int total;
  final int minutes;
  final int passMark;

  /// Số câu mỗi chương, chưa gồm câu điểm liệt.
  final Map<Chapter, int> distribution;
  final int criticalCount;

  /// Sai khi cách chia chương là ước lượng vì chưa có văn bản hướng dẫn.
  final bool officialDistribution;

  /// Thông tư 108/2026/TT-BCA: đề dài hơn, không còn câu điểm liệt.
  static final DateTime newFormatDate = DateTime(2027, 3, 1);

  static bool isNewFormat(DateTime examDate) =>
      !examDate.isBefore(newFormatDate);

  static ExamRules of(LicenseClass license, DateTime examDate) =>
      isNewFormat(examDate) ? _newRules(license) : _current[license]!;

  // Tổng số câu, thời gian, điểm đạt: Thông tư 12/2025/TT-BCA.
  // Cách chia chương: Công văn 2262/CSGT-P5.
  static final Map<LicenseClass, ExamRules> _current = {
    LicenseClass.a1: _old(25, 19, 21, [8, 1, 1, 0, 8, 6]),
    LicenseClass.a: _old(25, 19, 23, [8, 1, 1, 0, 8, 6]),
    LicenseClass.b1: _old(25, 19, 23, [8, 1, 1, 0, 8, 6]),
    LicenseClass.b: _old(30, 20, 27, [8, 1, 1, 1, 9, 9]),
    LicenseClass.c1: _old(35, 22, 32, [10, 1, 2, 1, 10, 10]),
    LicenseClass.c: _old(40, 24, 36, [10, 1, 2, 1, 14, 11]),
    LicenseClass.d: _old(45, 26, 41, [10, 1, 2, 1, 16, 14]),
  };

  static ExamRules _old(int total, int minutes, int pass, List<int> counts) =>
      ExamRules(
        total: total,
        minutes: minutes,
        passMark: pass,
        distribution: Map.fromIterables(Chapter.values, counts),
        criticalCount: 1,
        officialDistribution: true,
      );

  static const Map<LicenseClass, (int, int, int)> _newTotals = {
    LicenseClass.a1: (40, 27, 36),
    LicenseClass.a: (40, 27, 36),
    LicenseClass.b1: (50, 33, 45),
    LicenseClass.b: (50, 33, 45),
    LicenseClass.c1: (60, 40, 54),
    LicenseClass.c: (70, 47, 63),
    LicenseClass.d: (80, 53, 72),
  };

  static ExamRules _newRules(LicenseClass license) {
    final (total, minutes, pass) = _newTotals[license]!;
    return ExamRules(
      total: total,
      minutes: minutes,
      passMark: pass,
      distribution: _scale(_current[license]!.distribution, total),
      criticalCount: 0,
      officialDistribution: false,
    );
  }

  /// Chia [total] câu theo tỉ lệ cũ, phần dư dành cho chương có số lẻ lớn nhất.
  static Map<Chapter, int> _scale(Map<Chapter, int> base, int total) {
    final sum = base.values.fold(0, (a, b) => a + b);
    final exact = base.map((c, n) => MapEntry(c, n * total / sum));
    final result = exact.map((c, x) => MapEntry(c, x.floor()));
    final byRemainder = exact.keys.toList()
      ..sort(
        (a, b) => (exact[b]! - result[b]!).compareTo(exact[a]! - result[a]!),
      );
    var left = total - result.values.fold(0, (a, b) => a + b);
    for (final chapter in byRemainder) {
      if (left-- <= 0) break;
      result[chapter] = result[chapter]! + 1;
    }
    return result;
  }
}
