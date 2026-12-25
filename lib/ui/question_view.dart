import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'theme.dart';

/// Nội dung một câu hỏi. Khi [reveal] bật, đáp án đúng và lời giải hiện ra.
class QuestionView extends StatelessWidget {
  const QuestionView({
    super.key,
    required this.question,
    required this.title,
    required this.selected,
    required this.reveal,
    required this.onSelect,
    this.critical = false,
    this.showImageDescription = false,
  });

  final Question question;
  final String title;
  final int? selected;
  final bool reveal;
  final bool critical;
  final bool showImageDescription;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          critical ? '$title · Câu điểm liệt' : title,
          style: theme.textTheme.labelLarge?.copyWith(
            color: critical ? scheme.error : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Text(question.text, style: theme.textTheme.titleMedium),
        if (question.image case final image?) ...[
          const SizedBox(height: 16),
          Center(child: QuestionImage(image)),
          if (showImageDescription)
            if (question.imageDescription case final text?) ...[
              const SizedBox(height: 8),
              Text(text, style: theme.textTheme.bodySmall),
            ],
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < question.options.length; i++) ...[
          _Option(
            index: i,
            text: question.options[i],
            selected: selected == i,
            state: !reveal
                ? null
                : i == question.answer
                ? true
                : selected == i
                ? false
                : null,
            onTap: onSelect == null ? null : () => onSelect!(i),
          ),
          const SizedBox(height: 8),
        ],
        if (reveal)
          if (question.explanation case final text?) ...[
            const SizedBox(height: 8),
            Text('Giải thích', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(text, style: theme.textTheme.bodyMedium),
          ],
      ],
    );
  }
}

class QuestionImage extends StatelessWidget {
  const QuestionImage(this.asset, {super.key, this.height = 160});

  final String asset;
  final double height;

  @override
  Widget build(BuildContext context) => asset.endsWith('.svg')
      ? SvgPicture.asset(asset, height: height)
      : Container(
          // Hình sa hình có nền trắng, nên giữ nền trắng ở chế độ tối.
          color: Colors.white,
          child: Image.asset(asset, fit: BoxFit.contain),
        );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.index,
    required this.text,
    required this.selected,
    required this.state,
    required this.onTap,
  });

  final int index;
  final String text;
  final bool selected;

  /// true: đúng, false: chọn sai, null: chưa chấm.
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (state) {
      true => scheme.correct,
      false => scheme.error,
      null => selected ? scheme.primary : null,
    };
    return Semantics(
      selected: selected,
      child: Material(
        color: accent?.withValues(alpha: 0.10) ?? scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: accent ?? scheme.outlineVariant,
            width: accent == null ? 1 : 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: switch (state) {
                    true => Icon(
                      Icons.check_circle,
                      size: 20,
                      color: accent,
                      semanticLabel: 'Đáp án đúng',
                    ),
                    false => Icon(
                      Icons.cancel,
                      size: 20,
                      color: accent,
                      semanticLabel: 'Bạn chọn sai',
                    ),
                    null => Text(
                      '${index + 1}.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  },
                ),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
