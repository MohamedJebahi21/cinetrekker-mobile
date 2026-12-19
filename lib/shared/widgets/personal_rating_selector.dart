import 'package:flutter/material.dart';

import '../../core/motion/haptic_service.dart';

/// A shared 0–10 personal rating with half-point adjustments.
class PersonalRatingSelector extends StatelessWidget {
  const PersonalRatingSelector({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.noRatingLabel,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final String label;
  final String noRatingLabel;

  void _select(double next) {
    if (next == value || onChanged == null) return;
    Haptics.selection();
    onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const gold = Color(0xFFFFC107);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value == 0
              ? noRatingLabel
              : '$label · ${value.toStringAsFixed(1)} / 10',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Row(
          children: List.generate(5, (index) {
            final threshold = (index + 1) * 2.0;
            return Expanded(
              child: Semantics(
                button: true,
                label: '$threshold / 10',
                selected: value >= threshold,
                child: IconButton(
                  tooltip: '$threshold / 10',
                  onPressed: onChanged == null
                      ? null
                      : () => _select(threshold),
                  icon: Icon(
                    value >= threshold
                        ? Icons.star_rounded
                        : value >= threshold - 1
                        ? Icons.star_half_rounded
                        : Icons.star_outline_rounded,
                    color: value >= threshold - 1
                        ? gold
                        : theme.colorScheme.outline,
                    size: 28,
                  ),
                ),
              ),
            );
          }),
        ),
        Slider(
          value: value,
          min: 0,
          max: 10,
          divisions: 20,
          label: value == 0 ? noRatingLabel : value.toStringAsFixed(1),
          onChanged: onChanged == null ? null : _select,
        ),
      ],
    );
  }
}
