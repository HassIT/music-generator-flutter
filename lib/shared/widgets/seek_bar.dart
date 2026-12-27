import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../utils/format_time.dart';

/// Seekbar with scrubbing: dragging updates a local value and only seeks on
/// release (mirrors the iOS `FullPlayer` scrubbing behaviour).
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _scrubbingSeconds;

  @override
  Widget build(BuildContext context) {
    final durationSeconds = widget.duration.inMilliseconds / 1000;
    final maxSeconds = durationSeconds > 0 ? durationSeconds : 1.0;
    final positionSeconds = _scrubbingSeconds ??
        (widget.position.inMilliseconds / 1000).clamp(0.0, maxSeconds);
    final shownSeconds = positionSeconds.clamp(0.0, maxSeconds);

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            activeTrackColor: AppColors.brand,
            inactiveTrackColor: AppColors.border,
            thumbColor: AppColors.knob,
            overlayColor: AppColors.accent.withValues(alpha: 0.15),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 9,
              elevation: 2,
            ),
          ),
          child: Slider(
            value: shownSeconds.toDouble(),
            min: 0,
            max: maxSeconds,
            onChanged: durationSeconds > 0
                ? (value) => setState(() => _scrubbingSeconds = value)
                : null,
            onChangeEnd: (value) {
              setState(() => _scrubbingSeconds = null);
              widget.onSeek(Duration(milliseconds: (value * 1000).round()));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Text(
                formatTime(shownSeconds),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text(
                formatTime(durationSeconds),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
