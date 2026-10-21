import 'dart:math' as math;

import 'package:flutter/material.dart';

/// An animated audio waveform visualizer bars component.
class VoiceWaveformVisualizer extends StatefulWidget {
  /// Number of waveform bars. Defaults to 5.
  final int barCount;

  /// Normalized audio level from 0.0 to 1.0.
  final double audioLevel;

  /// Active state of audio streaming.
  final bool isPlaying;

  /// Bar color. Defaults to [ColorScheme.primary].
  final Color? color;

  /// Height of the waveform container. Defaults to 36.
  final double height;

  /// Width of each individual bar. Defaults to 4.
  final double barWidth;

  /// Creates a [VoiceWaveformVisualizer].
  const VoiceWaveformVisualizer({
    super.key,
    this.barCount = 5,
    this.audioLevel = 0.0,
    this.isPlaying = true,
    this.color,
    this.height = 36,
    this.barWidth = 4,
  });

  @override
  State<VoiceWaveformVisualizer> createState() =>
      _VoiceWaveformVisualizerState();
}

class _VoiceWaveformVisualizerState extends State<VoiceWaveformVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.color ?? Theme.of(context).colorScheme.primary;

    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        return SizedBox(
          height: widget.height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(widget.barCount, (index) {
              final phase = (index / widget.barCount) * 2 * math.pi;
              final wave =
                  (math.sin(_anim.value * 2 * math.pi + phase) + 1) / 2;
              final minHeight = widget.height * 0.15;
              final dynamicHeight = widget.isPlaying
                  ? minHeight +
                        (wave *
                            (widget.height - minHeight) *
                            math.max(0.25, widget.audioLevel))
                  : minHeight;

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: widget.barWidth,
                height: dynamicHeight,
                decoration: BoxDecoration(
                  color: activeColor,
                  borderRadius: BorderRadius.circular(widget.barWidth / 2),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
