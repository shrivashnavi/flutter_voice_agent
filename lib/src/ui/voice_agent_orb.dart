import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import '../core/voice_agent_state.dart';

/// A modern, responsive animated voice orb that reacts to state and audio levels.
///
/// Mimics the ChatGPT / Siri fluid AI voice interface.
class VoiceAgentOrb extends StatefulWidget {
  /// The reactive voice client controller.
  final VoiceAgentClient? controller;

  /// Explicit state (if controller is not provided).
  final VoiceAgentState state;

  /// Live audio level from 0.0 to 1.0 (if controller is not provided).
  final double audioLevel;

  /// The diameter of the orb. Defaults to 180.
  final double size;

  /// Custom primary theme color. If null, adopts current state theme color.
  final Color? primaryColor;

  /// Custom secondary gradient color.
  final Color? secondaryColor;

  /// Optional tap callback (e.g. to toggle listening or activate).
  final VoidCallback? onTap;

  /// Creates a [VoiceAgentOrb].
  const VoiceAgentOrb({
    super.key,
    this.controller,
    this.state = VoiceAgentState.idle,
    this.audioLevel = 0.0,
    this.size = 180,
    this.primaryColor,
    this.secondaryColor,
    this.onTap,
  });

  @override
  State<VoiceAgentOrb> createState() => _VoiceAgentOrbState();
}

class _VoiceAgentOrbState extends State<VoiceAgentOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    widget.controller?.addListener(_onControllerUpdate);
  }

  @override
  void didUpdateWidget(covariant VoiceAgentOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerUpdate);
      widget.controller?.addListener(_onControllerUpdate);
    }
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerUpdate);
    _animController.dispose();
    super.dispose();
  }

  VoiceAgentState get _effectiveState =>
      widget.controller?.state ?? widget.state;

  double get _effectiveAudioLevel =>
      widget.controller?.currentAudioLevel ?? widget.audioLevel;

  Color _resolvePrimaryColor(VoiceAgentState state) {
    if (widget.primaryColor != null) return widget.primaryColor!;
    switch (state) {
      case VoiceAgentState.disconnected:
        return Colors.grey.shade600;
      case VoiceAgentState.connecting:
        return const Color(0xFF6366F1); // Indigo
      case VoiceAgentState.idle:
        return const Color(0xFF06B6D4); // Cyan
      case VoiceAgentState.listening:
        return const Color(0xFF10B981); // Emerald Green
      case VoiceAgentState.thinking:
        return const Color(0xFFF59E0B); // Amber
      case VoiceAgentState.speaking:
        return const Color(0xFF8B5CF6); // Violet / Purple
      case VoiceAgentState.interrupted:
        return const Color(0xFFEC4899); // Pink
      case VoiceAgentState.error:
        return const Color(0xFFEF4444); // Red
    }
  }

  Color _resolveSecondaryColor(VoiceAgentState state, Color primary) {
    if (widget.secondaryColor != null) return widget.secondaryColor!;
    switch (state) {
      case VoiceAgentState.listening:
        return const Color(0xFF06B6D4);
      case VoiceAgentState.speaking:
        return const Color(0xFF3B82F6);
      case VoiceAgentState.thinking:
        return const Color(0xFFEF4444);
      default:
        return primary.withValues(alpha: 0.6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _effectiveState;
    final level = _effectiveAudioLevel;
    final primary = _resolvePrimaryColor(state);
    final secondary = _resolveSecondaryColor(state, primary);

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _animController,
        builder: (context, _) {
          return CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _OrbPainter(
              progress: _animController.value,
              audioLevel: level,
              primaryColor: primary,
              secondaryColor: secondary,
              state: state,
            ),
          );
        },
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  final double progress;
  final double audioLevel;
  final Color primaryColor;
  final Color secondaryColor;
  final VoiceAgentState state;

  _OrbPainter({
    required this.progress,
    required this.audioLevel,
    required this.primaryColor,
    required this.secondaryColor,
    required this.state,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.35;
    final dynamicBoost = audioLevel * (size.width * 0.12);

    // 1. Outer ambient glow ring
    final glowPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.18 + (audioLevel * 0.15))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 28 + (audioLevel * 20));
    canvas.drawCircle(center, baseRadius + 18 + dynamicBoost, glowPaint);

    // 2. Secondary ripple aura
    final rippleRadius =
        baseRadius + (math.sin(progress * 2 * math.pi) * 6) + dynamicBoost;
    final ripplePaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              secondaryColor.withValues(alpha: 0.35),
              primaryColor.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: center, radius: rippleRadius + 12),
          );
    canvas.drawCircle(center, rippleRadius + 12, ripplePaint);

    // 3. Fluid morphing core orb
    final angle = progress * 2 * math.pi;
    final path = Path();
    const segments = 36;
    final effectiveRadius = baseRadius + (audioLevel * 14);

    for (int i = 0; i <= segments; i++) {
      final theta = (i / segments) * 2 * math.pi;
      final wave = math.sin(theta * 3 + angle * 2) * (4 + (audioLevel * 10));
      final r = effectiveRadius + wave;
      final x = center.dx + r * math.cos(theta);
      final y = center.dy + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final coreGradient = SweepGradient(
      transform: GradientRotation(angle),
      colors: [
        primaryColor,
        secondaryColor,
        primaryColor.withValues(alpha: 0.9),
        primaryColor,
      ],
    );

    final corePaint = Paint()
      ..shader = coreGradient.createShader(
        Rect.fromCircle(center: center, radius: effectiveRadius),
      );
    canvas.drawPath(path, corePaint);

    // 4. Center shine highlight
    final shinePaint = Paint()
      ..shader =
          RadialGradient(
            center: const Alignment(-0.3, -0.3),
            radius: 0.7,
            colors: [
              Colors.white.withValues(alpha: 0.65),
              Colors.white.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: center, radius: effectiveRadius * 0.7),
          );
    canvas.drawCircle(center, effectiveRadius * 0.7, shinePaint);
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.audioLevel != audioLevel ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.state != state;
  }
}
