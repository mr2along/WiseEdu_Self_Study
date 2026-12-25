import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../mirrors.dart';
import 'controls.dart';

/// Cụm chỉnh gương: chọn gương rồi giữ mũi tên, như nút gương điện trên xe.
class MirrorPanel extends StatefulWidget {
  const MirrorPanel({
    super.key,
    required this.mirrors,
    required this.choices,
    required this.onChanged,
    required this.onDone,
  });

  final Mirrors mirrors;
  final List<Mirror> choices;
  final ValueChanged<Mirrors> onChanged;
  final VoidCallback onDone;

  @override
  State<MirrorPanel> createState() => _MirrorPanelState();
}

class _MirrorPanelState extends State<MirrorPanel> {
  Mirror _mirror = Mirror.left;

  void _nudge(double turn, double tip) =>
      widget.onChanged(widget.mirrors.nudge(_mirror, turn, tip));

  @override
  Widget build(BuildContext context) => Container(
    width: 300,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xF21B1E22),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        SegmentedButton<Mirror>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            foregroundColor: Colors.white,
            selectedBackgroundColor: const Color(0xFFF2F2EE),
            selectedForegroundColor: const Color(0xFF15181B),
            side: const BorderSide(color: Color(0xFF59606A)),
          ),
          segments: [
            for (final m in widget.choices)
              ButtonSegment(value: m, label: Text(m.label)),
          ],
          selected: {_mirror},
          onSelectionChanged: (v) => setState(() => _mirror = v.first),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            _Arrow(Icons.arrow_back, 'Xoay gương sang trái', () {
              _nudge(-0.006, 0);
            }),
            Column(
              spacing: 6,
              children: [
                _Arrow(Icons.arrow_upward, 'Ngửa gương lên', () {
                  _nudge(0, 0.004);
                }),
                _Arrow(Icons.arrow_downward, 'Cụp gương xuống', () {
                  _nudge(0, -0.004);
                }),
              ],
            ),
            _Arrow(Icons.arrow_forward, 'Xoay gương sang phải', () {
              _nudge(0.006, 0);
            }),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () => widget.onChanged(widget.mirrors.reset(_mirror)),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Về chuẩn'),
            ),
            FilledButton(onPressed: widget.onDone, child: const Text('Xong')),
          ],
        ),
      ],
    ),
  );
}

/// Mũi tên lặp lại khi giữ.
class _Arrow extends StatefulWidget {
  const _Arrow(this.icon, this.tooltip, this.onStep);

  final IconData icon;
  final String tooltip;
  final VoidCallback onStep;

  @override
  State<_Arrow> createState() => _ArrowState();
}

class _ArrowState extends State<_Arrow> {
  Timer? _repeat;

  void _start() {
    _repeat?.cancel();
    _repeat = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) => widget.onStep(),
    );
  }

  void _stop() => _repeat?.cancel();

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _start(),
    onPointerUp: (_) => _stop(),
    onPointerCancel: (_) => _stop(),
    // Chạm nhanh hoặc bấm bằng trình đọc màn hình thì nhích một nấc.
    child: PanelButton(
      icon: widget.icon,
      tooltip: widget.tooltip,
      onPressed: widget.onStep,
    ),
  );
}
