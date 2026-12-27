import 'package:material_ui/material_ui.dart';

import 'ad_banner.dart';

const _sections = <(String, List<String>)>[
  (
    'Tuổi tối thiểu',
    [
      'Đủ 16 tuổi: xe gắn máy.',
      'Đủ 18 tuổi: hạng A1, A, B1, B, C1.',
      'Đủ 21 tuổi: hạng C, BE.',
      'Đủ 24 tuổi: hạng D1, D2.',
      'Đủ 27 tuổi: hạng D.',
    ],
  ),
  (
    'Tốc độ tối đa trong khu đông dân cư',
    [
      'Đường đôi, đường một chiều có từ hai làn xe cơ giới: 60 km/h.',
      'Đường hai chiều, đường một chiều có một làn xe cơ giới: 50 km/h.',
      'Xe gắn máy: 40 km/h.',
    ],
  ),
  (
    'Khoảng cách an toàn khi đường khô ráo',
    [
      'Tốc độ 60 km/h: 35 m.',
      'Trên 60 đến 80 km/h: 55 m.',
      'Trên 80 đến 100 km/h: 70 m.',
      'Trên 100 đến 120 km/h: 100 m.',
    ],
  ),
  (
    'Thứ tự đi qua nơi giao nhau',
    [
      '1. Xe đã vào trong giao lộ.',
      '2. Xe ưu tiên đang làm nhiệm vụ.',
      '3. Xe trên đường ưu tiên.',
      '4. Xe không bị vướng bên phải.',
      '5. Rẽ phải, rồi đi thẳng, rồi rẽ trái.',
    ],
  ),
  (
    'Hiệu lực báo hiệu',
    [
      '1. Hiệu lệnh của người điều khiển giao thông.',
      '2. Đèn tín hiệu.',
      '3. Biển báo hiệu.',
      '4. Vạch kẻ đường và dấu hiệu khác trên mặt đường.',
    ],
  ),
  (
    'Nồng độ cồn',
    ['Không được lái xe khi trong máu hoặc hơi thở có nồng độ cồn.'],
  ),
];

class TipsPage extends StatelessWidget {
  const TipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Con số cần nhớ')),
      bottomNavigationBar: const AdBanner(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final (title, lines) in _sections) ...[
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line),
              ),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }
}
