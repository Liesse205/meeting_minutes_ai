import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Live amplitude bars shown while recording. Bars animate with the microphone
/// level, and collapse to a flat line while paused.
class RecordingWaveform extends StatelessWidget {
  const RecordingWaveform({
    super.key,
    required this.amplitude,
    this.paused = false,
    this.barCount = 32,
    this.height = 64,
    this.color = AppColors.primary,
  });

  final double amplitude;
  final bool paused;
  final int barCount;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List<Widget>.generate(barCount, (int index) {
          // Deterministic pseudo-random shape so the bars do not all move together.
          final double wave = (math.sin(index * 0.55) + 1) / 2;
          final double relative = paused
              ? 0.06
              : (0.12 + amplitude * (0.35 + wave * 0.65));
          final double barHeight = (height * relative).clamp(4.0, height);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: 3.2,
            height: barHeight,
            decoration: BoxDecoration(
              color: paused
                  ? AppColors.textTertiary.withValues(alpha: 0.5)
                  : color,
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }
}

/// Pulsing red dot + "REC" label.
class RecordingIndicator extends StatefulWidget {
  const RecordingIndicator({
    super.key,
    required this.active,
    this.label = 'REC',
  });

  final bool active;
  final String label;

  @override
  State<RecordingIndicator> createState() => _RecordingIndicatorState();
}

class _RecordingIndicatorState extends State<RecordingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant RecordingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: widget.active ? AppColors.errorLight : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          FadeTransition(
            opacity: widget.active
                ? Tween<double>(begin: 0.25, end: 1).animate(_controller)
                : const AlwaysStoppedAnimation<double>(1),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: widget.active ? AppColors.error : AppColors.textTertiary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: widget.active ? AppColors.error : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
