import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/ambient.dart';
import '../data/app_state.dart';
import '../services/ambient_player.dart';

/// Nút chọn âm nền. Âm phát trong lúc nút còn trên màn hình.
class AmbientButton extends StatefulWidget {
  const AmbientButton({super.key, this.active = true, this.background = false});

  /// Tắt thì âm nền tạm dừng, để dừng cùng với giọng đọc.
  final bool active;

  /// Phát tiếp khi app chạy nền hoặc tắt màn hình.
  final bool background;

  @override
  State<AmbientButton> createState() => _AmbientButtonState();
}

class _AmbientButtonState extends State<AmbientButton>
    with WidgetsBindingObserver {
  final AmbientPlayer _player = AmbientPlayer.create();
  bool _visible = true;
  AmbientSound _playing = AmbientSound.off;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AmbientButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _visible = false;
    if (state == AppLifecycleState.resumed) _visible = true;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_player.dispose());
    super.dispose();
  }

  void _sync() {
    final state = AppScope.read(context);
    final on = widget.active && (_visible || widget.background);
    final sound = on ? state.ambient : AmbientSound.off;
    if (sound == _playing) return;
    _playing = sound;
    unawaited(
      sound == AmbientSound.off ? _player.pause() : _play(state, sound),
    );
  }

  Future<void> _play(AppState state, AmbientSound sound) async {
    if (await _player.play(sound, state.ambientVolume)) return;
    if (!mounted || state.ambient != sound) return;
    // Không phát được thì tắt hẳn, để số liệu so sánh không bị sai.
    state.ambient = AmbientSound.off;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Máy không phát được âm nền này.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final on = AppScope.of(context).ambient != AmbientSound.off;
    return IconButton(
      tooltip: 'Âm nền',
      isSelected: on,
      icon: const Icon(Icons.music_off_outlined),
      selectedIcon: const Icon(Icons.music_note),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => _AmbientSheet(onVolume: _player.setVolume),
      ),
    );
  }
}

class _AmbientSheet extends StatelessWidget {
  const _AmbientSheet({required this.onVolume});

  final ValueChanged<double> onVolume;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Âm nền khi học', style: theme.textTheme.titleLarge),
          ),
          RadioGroup<AmbientSound>(
            groupValue: state.ambient,
            onChanged: (value) => state.ambient = value!,
            child: Column(
              children: [
                for (final sound in AmbientSound.values)
                  RadioListTile(
                    value: sound,
                    title: Text(sound.label),
                    subtitle: Text(sound.note),
                  ),
              ],
            ),
          ),
          if (state.ambient != AmbientSound.off)
            Row(
              children: [
                const SizedBox(width: 16),
                const Icon(Icons.volume_down),
                Expanded(
                  child: Slider(
                    value: state.ambientVolume,
                    min: 0.05,
                    semanticFormatterCallback: (v) =>
                        'Âm lượng ${(v * 100).round()}%',
                    onChanged: (value) {
                      state.ambientVolume = value;
                      onVolume(value);
                    },
                  ),
                ),
                const Icon(Icons.volume_up),
                const SizedBox(width: 16),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bạn nhớ được bao nhiêu',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                for (final sound in AmbientSound.values)
                  _RecallRow(sound: sound, recall: state.recallWith(sound)),
                const SizedBox(height: 8),
                Text(
                  'Tính theo câu bạn trả lời lại từ hôm sau. Để so cho đúng, '
                  'hãy đổi âm nền theo từng ngày thay vì theo chương.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecallRow extends StatelessWidget {
  const _RecallRow({required this.sound, required this.recall});

  final AmbientSound sound;
  final Recall recall;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            sound == AmbientSound.off ? 'Không có âm nền' : sound.label,
          ),
        ),
        Text(
          recall.isEnough
              ? '${recall.percent}% (${recall.correct}/${recall.total} câu)'
              : 'Mới có ${recall.total}/${Recall.enough} câu',
        ),
      ],
    ),
  );
}
