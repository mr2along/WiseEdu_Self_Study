/// Sáu chương của bộ 600 câu (Công văn 2262/CSGT-P5).
enum Chapter {
  rules('Quy định chung và quy tắc giao thông', 'Quy tắc'),
  culture('Văn hóa giao thông, PCCC, cứu nạn', 'Văn hóa'),
  driving('Kỹ thuật lái xe', 'Kỹ thuật'),
  vehicle('Cấu tạo và sửa chữa', 'Cấu tạo'),
  signs('Báo hiệu đường bộ', 'Báo hiệu'),
  situations('Sa hình và xử lý tình huống', 'Sa hình');

  const Chapter(this.title, this.shortTitle);
  final String title;
  final String shortTitle;
}

/// Ngân hàng câu hỏi con: xe máy dùng 250 câu, B1 dùng 300 câu, ô tô dùng cả 600.
enum BankGroup { motorcycle, b1, car }

enum LicenseClass {
  a1('A1', 'Xe máy đến 125 cm³', BankGroup.motorcycle),
  a('A', 'Xe máy trên 125 cm³', BankGroup.motorcycle),
  b1('B1', 'Xe ba bánh', BankGroup.b1),
  b('B', 'Ô tô đến 8 chỗ, tải đến 3,5 tấn', BankGroup.car),
  c1('C1', 'Tải trên 3,5 đến 7,5 tấn', BankGroup.car),
  c('C', 'Tải trên 7,5 tấn', BankGroup.car),
  d('D1, D2, D', 'Ô tô chở người trên 8 chỗ', BankGroup.car);

  const LicenseClass(this.label, this.description, this.bank);
  final String label;
  final String description;
  final BankGroup bank;
}

class Question {
  const Question({
    required this.id,
    required this.chapter,
    required this.text,
    required this.options,
    required this.answer,
    required this.groups,
    required this.criticalIn,
    this.image,
    this.imageDescription,
    this.explanation,
  });

  factory Question.fromJson(
    Map<String, dynamic> json, {
    String? imageDescription,
  }) {
    Set<BankGroup> groups(String key) => {
      for (final name in json[key] as List? ?? const [])
        BankGroup.values.byName(name as String),
    };
    final question = Question(
      id: json['id'] as int,
      chapter: Chapter.values.byName(json['chapter'] as String),
      text: json['text'] as String,
      options: (json['options'] as List).cast<String>(),
      answer: json['answer'] as int,
      groups: groups('groups'),
      criticalIn: groups('criticalIn'),
      image: json['image'] as String?,
      imageDescription: imageDescription,
      explanation: json['explanation'] as String?,
    );
    if (question.answer < 0 || question.answer >= question.options.length) {
      throw FormatException('Câu ${question.id}: đáp án nằm ngoài phương án');
    }
    return question;
  }

  final int id;
  final Chapter chapter;
  final String text;
  final List<String> options;

  /// Vị trí đáp án đúng trong [options], tính từ 0.
  final int answer;
  final Set<BankGroup> groups;
  final Set<BankGroup> criticalIn;
  final String? image;

  /// Lời tả [image] cho chế độ nghe. Chỉ tả những gì nhìn thấy, không nêu tên
  /// biển hay đáp án.
  final String? imageDescription;
  final String? explanation;

  bool isCritical(LicenseClass license) => criticalIn.contains(license.bank);
}
