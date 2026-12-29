import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// The ambient text scaler, reduced by one common factor if needed so the
/// widest of [texts] fits in [width] on one line. A single factor keeps
/// every label of a chart the same size.
TextScaler _fitting(
  BuildContext context,
  List<String> texts,
  TextStyle? style,
  double width,
) {
  final ambient = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  var widest = 0.0;
  for (final t in texts) {
    final p = TextPainter(
      text: TextSpan(text: t, style: style),
      textDirection: direction,
      textScaler: ambient,
      maxLines: 1,
    )..layout();
    widest = math.max(widest, p.width);
    p.dispose();
  }
  if (widest <= width || width <= 0) return ambient;
  final size = style?.fontSize ?? 14;
  return TextScaler.linear(ambient.scale(size) / size * width / widest);
}

/// Vertical bars, one per value, each with its value above and its label
/// below. Labels and values shrink together to fit narrow bars. Each bar is
/// read as "label: value".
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

  static const _padding = 2.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final top = values.fold(0, math.max);
    final valueStyle = theme.labelSmall;
    final labelStyle = theme.labelSmall?.copyWith(color: NikkiColors.textDim);
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth / values.length - 2 * _padding;
        final valueScaler = _fitting(
          context,
          [for (final v in values) '$v'],
          valueStyle,
          column,
        );
        final labelScaler = _fitting(context, labels, labelStyle, column);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Semantics(
                  label: '${labels[i]}: ${values[i]}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _padding),
                    child: Column(
                      children: [
                        Text(
                          '${values[i]}',
                          maxLines: 1,
                          softWrap: false,
                          textScaler: valueScaler,
                          style: valueStyle?.copyWith(
                            color: values[i] == 0
                                ? NikkiColors.textDim
                                : NikkiColors.text,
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
                                  : math.max(
                                      2,
                                      barAreaHeight * values[i] / top,
                                    ),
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
                        Text(
                          labels[i],
                          maxLines: 1,
                          softWrap: false,
                          textScaler: labelScaler,
                          style: labelStyle,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Horizontal bars, one row per value: label, bar, value. Labels stay on
/// one line, all shrinking together if the widest would take more than
/// 40% of the width. Each row is read as "label: value".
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
    final labelStyle = theme.bodyMedium?.copyWith(color: NikkiColors.textDim);
    return LayoutBuilder(
      builder: (context, constraints) {
        final labelScaler = _fitting(
          context,
          labels,
          labelStyle,
          constraints.maxWidth * 0.4,
        );
        return Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (var i = 0; i < values.length; i++)
              TableRow(
                children: [
                  Semantics(
                    label: '${labels[i]}: ${values[i]}',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: 4,
                        bottom: 4,
                        right: 8,
                      ),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        softWrap: false,
                        textScaler: labelScaler,
                        style: labelStyle,
                      ),
                    ),
                  ),
                  ExcludeSemantics(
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
                  ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        '${values[i]}',
                        textAlign: TextAlign.end,
                        style: theme.bodyMedium?.copyWith(
                          color: NikkiColors.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
