import 'package:material_ui/material_ui.dart';

import '../../ui/ad_banner.dart';
import '../../ui/theme.dart';
import '../car.dart';
import '../city_session.dart';
import '../course.dart';
import '../course_session.dart';
import '../game_store.dart';
import '../session.dart';
import '../street_view.dart';
import 'drive_page.dart';
import 'haul_page.dart';
import 'real_view.dart';

/// Chọn chế độ lái và bài cần luyện.
class DriveMenuPage extends StatefulWidget {
  const DriveMenuPage({super.key});

  @override
  State<DriveMenuPage> createState() => _DriveMenuPageState();
}

class _DriveMenuPageState extends State<DriveMenuPage> {
  GameStore? _store;
  bool _hasStreetView = false;

  @override
  void initState() {
    super.initState();
    GameStore.open().then((store) {
      if (mounted) setState(() => _store = store);
    });
    StreetView.available().then((value) {
      if (mounted) setState(() => _hasStreetView = value);
    });
  }

  Future<void> _drive(GameStore store, DriveSession Function() create) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DrivePage(create: create, store: store),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    return Scaffold(
      appBar: AppBar(title: const Text('Lái xe mô phỏng')),
      bottomNavigationBar: const AdBanner(),
      body: store == null
          ? const Center(child: CircularProgressIndicator())
          : _body(context, store),
    );
  }

  Widget _body(BuildContext context, GameStore store) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final transmission = store.transmission;
    final manual = transmission == Transmission.manual;
    final done = store.lessonsDone;
    final best = store.courseBest, city = store.cityBest;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SegmentedButton<Transmission>(
          segments: [
            for (final t in Transmission.values)
              ButtonSegment(value: t, label: Text(t.label)),
          ],
          selected: {transmission},
          onSelectionChanged: (v) =>
              setState(() => store.transmission = v.first),
        ),
        const SizedBox(height: 6),
        Text(
          manual
              ? 'Không có chân côn, nhưng bạn phải tự lên và về số.'
              : 'Số tự động được miễn bài thay đổi số trên đường bằng.',
          style: theme.textTheme.bodySmall,
        ),
        if (RealView.supported)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Đồ họa chân thật'),
            subtitle: Text(
              [
                'Tắt đi nếu hình bị giật hoặc máy nóng.',
                if (store.realReport case final report?)
                  'Lần gần nhất: $report',
              ].join('\n'),
            ),
            value: store.realistic,
            onChanged: (v) => setState(() {
              store.realistic = v;
              if (v) store.realHybrid = true;
            }),
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: scheme.onPrimaryContainer),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Thi sa hình hạng B',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${manual ? 11 : 10} bài liên hoàn, 18 phút, đạt từ 80 điểm.'
                  '${best == null ? '' : ' Cao nhất: $best điểm.'}',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => _drive(
                    store,
                    () => CourseSession(transmission: transmission),
                  ),
                  child: const Text('Vào thi'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lái tự do trên đường', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Đi tới ${CitySession.goals} điểm hẹn trong phố có đèn tín '
                'hiệu, xe cộ và người qua đường.'
                '${city == null ? '' : ' Cao nhất: $city điểm.'}',
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => _drive(
                  store,
                  () => CitySession(transmission: transmission),
                ),
                child: const Text('Lái tự do'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Xe tải đường dài', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Ngồi cabin lái đầu kéo, nhận hàng, chạy quốc lộ và đỗ vào kho '
                'để lấy tiền công.'
                '${store.haulTrips == 0 ? '' : ' Đã giao ${store.haulTrips} chuyến.'}',
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => HaulPage(store: store),
                    ),
                  );
                  if (mounted) setState(() {});
                },
                child: const Text('Nhận chuyến'),
              ),
            ],
          ),
        ),
        if (StreetView.supported) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Xem đường thật', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  _hasStreetView
                      ? 'Lái trên ảnh Google Street View bằng vô lăng, ga và '
                            'phanh. Cần có mạng.'
                      : 'Chưa dùng được: bản này chưa có khóa Google Maps.',
                ),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: _hasStreetView ? StreetView.open : null,
                  child: const Text('Mở Street View'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text('Luyện từng bài', style: theme.textTheme.titleMedium),
        for (final lesson in Course.lessons)
          if (manual || lesson.kind != LessonKind.gears)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Text('${lesson.number}')),
              title: Text(lesson.title),
              subtitle: Text(lesson.hint),
              trailing: done.contains(lesson.number)
                  ? Icon(
                      Icons.check_circle,
                      color: scheme.correct,
                      semanticLabel: 'Đã làm đúng',
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () => _drive(
                store,
                () => CourseSession(
                  transmission: transmission,
                  practice: lesson.number,
                ),
              ),
            ),
        const SizedBox(height: 16),
        Text(
          'Mức trừ điểm theo Thông tư 12/2025/TT-BCA, kích thước hình theo '
          'QCVN 15:2026/BCA. Sân chỉ để minh họa: thứ tự các bài mỗi nơi mỗi '
          'khác, và game không thay thế giờ tập trên xe thật.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
