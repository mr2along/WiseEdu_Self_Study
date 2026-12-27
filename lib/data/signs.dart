class RoadSign {
  const RoadSign(this.code, this.name);
  final String code;
  final String name;
  String get asset => 'assets/signs/$code.svg';
}

const signGroups = <(String, List<RoadSign>)>[
  (
    'Biển báo cấm',
    [
      RoadSign('P.101', 'Đường cấm'),
      RoadSign('P.102', 'Cấm đi ngược chiều'),
      RoadSign('P.115', 'Hạn chế trọng tải toàn bộ xe'),
      RoadSign('P.117', 'Hạn chế chiều cao'),
      RoadSign('P.123a', 'Cấm rẽ trái'),
      RoadSign('P.123b', 'Cấm rẽ phải'),
      RoadSign('P.127', 'Tốc độ tối đa cho phép'),
      RoadSign('P.130', 'Cấm dừng xe và đỗ xe'),
      RoadSign('P.131a', 'Cấm đỗ xe'),
    ],
  ),
  (
    'Biển báo nguy hiểm và cảnh báo',
    [
      RoadSign('W.205a', 'Đường giao nhau cùng cấp'),
      RoadSign('W.207a', 'Giao nhau với đường không ưu tiên'),
      RoadSign('W.208', 'Giao nhau với đường ưu tiên'),
      RoadSign('W.209', 'Giao nhau có tín hiệu đèn'),
      RoadSign('W.233', 'Nguy hiểm khác'),
    ],
  ),
  (
    'Biển hiệu lệnh',
    [
      RoadSign('R.122', 'Dừng lại'),
      RoadSign('R.301a', 'Chỉ được đi thẳng'),
      RoadSign('R.306', 'Tốc độ tối thiểu cho phép'),
    ],
  ),
  (
    'Biển chỉ dẫn',
    [
      RoadSign('I.401', 'Bắt đầu đường ưu tiên'),
      RoadSign('I.402', 'Hết đoạn đường ưu tiên'),
      RoadSign('I.407a', 'Đường một chiều'),
      RoadSign('I.408', 'Nơi đỗ xe'),
    ],
  ),
];
