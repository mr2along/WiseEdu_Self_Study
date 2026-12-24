import 'dart:math';

import '../data/models.dart';

/// Số thứ tự của ngày theo lịch trên máy, để so sánh ngày mà không vướng giờ.
int dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// Lịch ôn của một câu theo phương pháp lặp lại ngắt quãng.
class Review {
  const Review({required this.box, required this.due, required this.first});

  factory Review.fromJson(List<dynamic> json) =>
      Review(box: json[0] as int, due: json[1] as int, first: json[2] as int);

  /// Câu nhớ càng chắc thì khoảng cách tới lần ôn sau càng dài.
  static const _intervals = [0, 1, 3, 7, 16, 35];
  static const _firstCorrectBox = 2;

  final int box;

  /// Ngày cần ôn lại và ngày gặp câu này lần đầu, tính bằng [dayNumber].
  final int due;
  final int first;

  static Review next(
    Review? previous, {
    required bool correct,
    required int today,
  }) {
    final first = previous?.first ?? today;
    if (!correct) return Review(box: 0, due: today, first: first);
    // Trả lời đúng trước hạn thì giữ nguyên lịch, tránh đẩy câu đi quá xa.
    if (previous != null && previous.due > today) return previous;
    final box = previous == null
        ? _firstCorrectBox
        : min(previous.box + 1, _intervals.length - 1);
    return Review(box: box, due: today + _intervals[box], first: first);
  }

  List<int> toJson() => [box, due, first];
}

/// Bài học của hôm nay: câu đến hạn ôn, rồi tới câu mới.
class StudyPlan {
  const StudyPlan({
    required this.due,
    required this.fresh,
    required this.unseen,
    required this.daysLeft,
  });

  factory StudyPlan.build({
    required LicenseClass license,
    required List<Question> questions,
    required Review? Function(int id) reviewOf,
    required int today,
    required int? examDay,
  }) {
    final due = <Question>[];
    final unseen = <Question>[];
    var startedToday = 0;
    for (final q in questions) {
      final review = reviewOf(q.id);
      if (review == null) {
        unseen.add(q);
      } else {
        if (review.first == today) startedToday++;
        if (review.due <= today) due.add(q);
      }
    }
    due.sort((a, b) => reviewOf(a.id)!.due.compareTo(reviewOf(b.id)!.due));
    // Câu điểm liệt học trước, phần còn lại theo thứ tự chương.
    final ordered = [
      ...unseen.where((q) => q.isCritical(license)),
      ...unseen.where((q) => !q.isCritical(license)),
    ];
    final days = _learningDays(today, examDay);
    // Tính cả câu đã học hôm nay để chỉ tiêu không đổi giữa ngày.
    final quota = ((unseen.length + startedToday) / days).ceil();
    return StudyPlan(
      due: due,
      fresh: ordered.take(max(0, quota - startedToday)).toList(),
      unseen: unseen.length,
      daysLeft: days,
    );
  }

  static const defaultDays = 30;

  /// Số ngày để học câu mới; chừa hai ngày cuối chỉ để ôn lại.
  static int _learningDays(int today, int? examDay) {
    if (examDay == null || examDay < today) return defaultDays;
    final left = examDay - today;
    return max(1, left > 4 ? left - 2 : left);
  }

  final List<Question> due;
  final List<Question> fresh;

  /// Tổng số câu chưa gặp lần nào.
  final int unseen;
  final int daysLeft;

  List<Question> get questions => [...due, ...fresh];
}

/// Hàng đợi của một buổi học: câu trả lời sai quay lại sau vài câu.
class StudySession {
  StudySession(List<Question> questions)
    : _queue = [...questions],
      total = questions.length;

  static const _retryGap = 4;

  final List<Question> _queue;
  final int total;

  Question? get current => _queue.firstOrNull;
  int get done => total - _queue.length;

  void answered({required bool correct}) {
    final question = _queue.removeAt(0);
    if (!correct) _queue.insert(min(_retryGap, _queue.length), question);
  }
}
