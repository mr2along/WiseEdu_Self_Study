import 'package:material_ui/material_ui.dart';

import '../game_store.dart';
import '../haul_session.dart';
import '../highway.dart';
import 'drive_page.dart';

/// 1250 nghìn thành "1.250.000 đ".
String formatMoney(int thousands) {
  final digits = '$thousands';
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return thousands == 0 ? '0 đ' : '$out.000 đ';
}

/// Bảng nhận chuyến hàng của chế độ xe tải.
class HaulPage extends StatefulWidget {
  const HaulPage({super.key, required this.store});

  final GameStore store;

  @override
  State<HaulPage> createState() => _HaulPageState();
}

class _HaulPageState extends State<HaulPage> {
  Future<void> _drive(Job job) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            DrivePage(create: () => HaulSession(job), store: widget.store),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final store = widget.store;
    final city = store.haulCity, trips = store.haulTrips;
    final next = Cargo.all.where((c) => c.trips > trips).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Xe tải đường dài')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            formatMoney(store.haulMoney),
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'Tiền công trong game, sau $trips chuyến. Xe đang ở kho '
            '${Highway.depots[city].name}.',
          ),
          if (next != null) ...[
            const SizedBox(height: 4),
            Text(
              'Giao thêm ${next.trips - trips} chuyến để được chở '
              '${next.name.toLowerCase()}.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 20),
          Text('Chuyến đang chờ', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final job in Job.offers(city, trips))
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(job.cargo.color),
                  child: const Icon(
                    Icons.local_shipping,
                    color: Color(0xFF15181B),
                  ),
                ),
                title: Text('${job.cargo.name} đi ${job.goal.name}'),
                subtitle: Text(
                  '${(job.distance / 1000).toStringAsFixed(1).replaceAll('.', ',')} km, '
                  '${job.cargo.tonnes.round()} tấn, hạn '
                  '${formatDuration(job.deadline)} phút\n'
                  '${formatMoney(job.pay)}',
                ),
                isThreeLine: true,
                trailing: Icon(Icons.chevron_right, color: scheme.primary),
                onTap: () => _drive(job),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Lái đầu kéo kèm rơ moóc: ôm cua rộng hơn và phanh sớm hơn xe con. '
            'Chạy đều tốc độ thì bấm nút đồng hồ để giữ ga; bật xi nhan khi '
            'đổi làn. Buông vô lăng lúc chạy nhanh, xe tự ôm theo đường. '
            'Đường và khoảng cách đã rút gọn, không giống thực tế.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
