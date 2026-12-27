/// Âm nền khi học. Tên và thứ tự các giá trị được lưu trên máy, nên chỉ thêm
/// vào cuối.
enum AmbientSound {
  off('Tắt', 'Không phát âm nền.', null),
  pink(
    'Tiếng ồn hồng',
    'Tiếng rì rào đều như mưa, giúp che tiếng ồn xung quanh.',
    'assets/audio/pink.wav',
  ),
  theta(
    'Nhịp 6 Hz (thử nghiệm)',
    'Cần tai nghe hai bên. Chưa có bằng chứng chắc chắn là giúp nhớ tốt hơn; '
        'một nghiên cứu ghi nhận điểm bài kiểm tra giảm khi nghe loại âm này.',
    'assets/audio/theta.wav',
  );

  const AmbientSound(this.label, this.note, this.asset);
  final String label;
  final String note;
  final String? asset;
}

/// Số câu còn nhớ khi gặp lại từ hôm sau, gộp theo âm nền lúc học câu đó.
class Recall {
  const Recall(this.correct, this.total);

  /// Ít câu hơn mức này thì tỉ lệ còn dao động nhiều, chưa nên so sánh.
  static const enough = 30;

  final int correct;
  final int total;

  bool get isEnough => total >= enough;
  int get percent => (correct * 100 / total).round();

  Recall add({required bool correct}) =>
      Recall(this.correct + (correct ? 1 : 0), total + 1);
}
