import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Slider styled like the iOS `BubbleSlider` / web app: thick bar, sand fill
/// and a round knob showing the current value.
class BubbleSlider extends StatefulWidget {
  const BubbleSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
    this.step = 1,
    this.text,
    this.smallText,
    this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final double step;
  final String label;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final String Function(double value)? text;
  final bool Function(double value)? smallText;

  @override
  State<BubbleSlider> createState() => _BubbleSliderState();
}

class _BubbleSliderState extends State<BubbleSlider> {
  bool _dragging = false;

  double _snap(double value) {
    final step = widget.step <= 0 ? 1.0 : widget.step;
    final steps = ((value - widget.min) / step).round();
    final snapped = widget.min + steps * step;
    return snapped.clamp(widget.min, widget.max).toDouble();
  }

  void _adjust(int direction) {
    final next = _snap(
      widget.value + direction * (widget.step <= 0 ? 1 : widget.step),
    );
    if ((next - widget.value).abs() > 1e-9) {
      widget.onChanged(next);
      widget.onChangeEnd?.call(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    const knob = 46.0;
    const barHeight = 44.0;
    final span = widget.max - widget.min;
    final progress = span > 0
        ? ((widget.value - widget.min) / span).clamp(0.0, 1.0)
        : 0.0;
    String formatLabel(double value) =>
        widget.text?.call(value) ?? value.round().toString();
    final labelText = formatLabel(widget.value);
    final small = widget.smallText?.call(widget.value) ?? false;
    final step = widget.step <= 0 ? 1.0 : widget.step;
    final increasedLabel = formatLabel(
      _snap(widget.value + step),
    );
    final decreasedLabel = formatLabel(
      _snap(widget.value - step),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final x = (width - knob) * progress;

        void updateFromDx(double dx) {
          final usable = (width - knob) <= 0 ? 1.0 : width - knob;
          final q = ((dx - knob / 2) / usable).clamp(0.0, 1.0);
          final snapped = _snap(widget.min + q * span);
          if ((snapped - widget.value).abs() > 1e-9) {
            widget.onChanged(snapped);
          }
        }

        return Semantics(
          label: widget.label,
          value: labelText,
          increasedValue: increasedLabel,
          decreasedValue: decreasedLabel,
          slider: true,
          onIncrease: () => _adjust(1),
          onDecrease: () => _adjust(-1),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => updateFromDx(details.localPosition.dx),
            onHorizontalDragStart: (details) {
              setState(() => _dragging = true);
              updateFromDx(details.localPosition.dx);
            },
            onHorizontalDragUpdate: (details) =>
                updateFromDx(details.localPosition.dx),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              widget.onChangeEnd?.call(widget.value);
            },
            onHorizontalDragCancel: () {
              setState(() => _dragging = false);
              widget.onChangeEnd?.call(widget.value);
            },
            child: SizedBox(
              height: knob,
              width: width,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: (knob - barHeight) / 2,
                    child: Container(
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(barHeight / 2),
                        border: Border.all(color: AppColors.border),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: (knob - barHeight) / 2,
                    child: Container(
                      width: x + knob / 2 + 1,
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: AppColors.brand,
                        borderRadius: BorderRadius.circular(barHeight / 2),
                      ),
                    ),
                  ),
                  Positioned(
                    left: x,
                    top: 0,
                    child: Container(
                      width: knob,
                      height: knob,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.knob,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _dragging ? AppColors.accent : AppColors.brand,
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labelText,
                            maxLines: 1,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: small ? 10 : 13,
                              fontWeight: FontWeight.bold,
                              letterSpacing: small ? 0.4 : 0,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
