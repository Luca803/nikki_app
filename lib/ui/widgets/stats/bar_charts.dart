import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// Vertical bars, one per value, each with its value above and its label
/// below. Labels shrink to fit a narrow bar rather than overflow. Each bar
/// is read as "label: value".
class VerticalBarChart extends StatelessWidget {
  const VerticalBarChart({
    super.key,
    required this.values,
    required this.labels,
    this.barAreaHeight = 96,
  });

  final List<int> values;
  final List<String> labels;
  final double barAreaHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final top = values.fold(0, math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Semantics(
              label: '${labels[i]}: ${values[i]}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${values[i]}',
                        style: theme.labelSmall?.copyWith(
                          color: values[i] == 0
                              ? NikkiColors.textDim
                              : NikkiColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: barAreaHeight,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: top == 0
                              ? 2
                              : math.max(2, barAreaHeight * values[i] / top),
                          decoration: BoxDecoration(
                            color: values[i] == 0
                                ? NikkiColors.surfaceHigh
                                : NikkiColors.accent,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labels[i],
                        style: theme.labelSmall?.copyWith(
                          color: NikkiColors.textDim,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Horizontal bars, one row per value: label, bar, value. Each row is read
/// as "label: value".
class HorizontalBarChart extends StatelessWidget {
  const HorizontalBarChart({
    super.key,
    required this.values,
    required this.labels,
  });

  final List<int> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final top = values.fold(0, math.max);
    return Column(
      children: [
        for (var i = 0; i < values.length; i++)
          Semantics(
            label: '${labels[i]}: ${values[i]}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    // Shrinks rather than breaking a word at large text.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        style: theme.bodyMedium?.copyWith(
                          color: NikkiColors.textDim,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: top == 0 ? 0 : values[i] / top,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: NikkiColors.accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${values[i]}',
                    style: theme.bodyMedium?.copyWith(color: NikkiColors.text),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
