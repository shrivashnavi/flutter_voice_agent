import 'dart:async';
import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';
import 'voice_agent_orb.dart';

/// A sleek, minimalist voice agent screen inspired by Gemini Live and Claude Voice.
///
/// Features dynamic state indicators (Listening, Thinking, Speaking) with clear
/// visual feedback and real audio voice output.
class VoiceAgentView extends StatefulWidget {
  /// The reactive voice client controller.
  final VoiceAgentClient controller;

  /// Optional custom title.
  final String? title;

  /// Whether to show live subtitle transcripts. Defaults to true.
  final bool showTranscripts;

  /// Callback when user closes or exits the session.
  final VoidCallback? onClose;

  /// Custom background decoration.
  final BoxDecoration? backgroundDecoration;

  /// Creates a [VoiceAgentView].
  const VoiceAgentView({
    super.key,
    required this.controller,
    this.title,
    this.showTranscripts = true,
    this.onClose,
    this.backgroundDecoration,
  });

  @override
  State<VoiceAgentView> createState() => _VoiceAgentViewState();
}

class _VoiceAgentViewState extends State<VoiceAgentView> {
  StreamSubscription? _transcriptSub;
  VoiceAgentMessage? _latestMessage;

  @override
  void initState() {
    super.initState();
    _transcriptSub = widget.controller.transcriptStream.listen((msg) {
      if (mounted) setState(() => _latestMessage = msg);
    });
  }

  @override
  void dispose() {
    _transcriptSub?.cancel();
    super.dispose();
  }

  Widget _buildStateBadge(VoiceAgentState state) {
    Color badgeColor;
    IconData badgeIcon;
    String badgeText;

    switch (state) {
      case VoiceAgentState.listening:
        badgeColor = const Color(0xFF10B981); // Emerald Green
        badgeIcon = Icons.mic_rounded;
        badgeText = 'Listening...';
        break;
      case VoiceAgentState.speaking:
        badgeColor = const Color(0xFF8B5CF6); // Electric Violet
        badgeIcon = Icons.volume_up_rounded;
        badgeText = 'Speaking...';
        break;
      case VoiceAgentState.thinking:
        badgeColor = const Color(0xFFF59E0B); // Amber
        badgeIcon = Icons.auto_awesome_rounded;
        badgeText = 'Thinking...';
        break;
      case VoiceAgentState.connecting:
        badgeColor = const Color(0xFF6366F1);
        badgeIcon = Icons.sync_rounded;
        badgeText = 'Connecting...';
        break;
      case VoiceAgentState.error:
        badgeColor = const Color(0xFFEF4444);
        badgeIcon = Icons.error_outline_rounded;
        badgeText = 'Error';
        break;
      default:
        badgeColor = const Color(0xFF06B6D4); // Cyan
        badgeIcon = Icons.touch_app_rounded;
        badgeText = 'Tap bubble to talk';
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(24),
        border:
            Border.all(color: badgeColor.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: badgeColor.withValues(alpha: 0.2),
            blurRadius: 14,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, color: badgeColor, size: 18),
          const SizedBox(width: 8),
          Text(
            badgeText,
            style: TextStyle(
              color: badgeColor,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.controller;

    return AnimatedBuilder(
      animation: client,
      builder: (context, _) {
        final state = client.state;
        final isMuted = client.isMuted;
        final isSpeaking = state == VoiceAgentState.speaking;

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Container(
            decoration: widget.backgroundDecoration ??
                const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.15,
                    colors: [
                      Color(0xFF0F172A), // Deep navy center glow
                      Color(0xFF020617), // Deep OLED black
                    ],
                  ),
                ),
            child: SafeArea(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 1. Top Bar
                  Positioned(
                    top: 16,
                    left: 20,
                    right: 20,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (widget.title != null)
                          Text(
                            widget.title!,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        IconButton(
                          icon: const Icon(Icons.close,
                              color: Colors.white60, size: 24),
                          onPressed: widget.onClose ??
                              () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                  ),

                  // 2. Center: The Mesmerizing Fluid Bubble with overlay icon
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () {
                            client.toggleListening();
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              VoiceAgentOrb(
                                controller: client,
                                size: 240,
                              ),
                              // Centered icon inside the bubble
                              Icon(
                                state == VoiceAgentState.listening
                                    ? Icons.mic_rounded
                                    : state == VoiceAgentState.speaking
                                        ? Icons.graphic_eq_rounded
                                        : state == VoiceAgentState.thinking
                                            ? Icons.auto_awesome_rounded
                                            : Icons.touch_app_rounded,
                                color: Colors.white.withValues(alpha: 0.85),
                                size: 38,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Prominent, clear state pill right below the bubble
                        _buildStateBadge(state),
                      ],
                    ),
                  ),

                  // 3. Subtitles: Real spoken words displayed prominently
                  if (widget.showTranscripts &&
                      _latestMessage != null &&
                      _latestMessage!.text.isNotEmpty)
                    Positioned(
                      bottom: client.pendingConfirmation != null ? 220 : 110,
                      left: 28,
                      right: 28,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        opacity: _latestMessage!.text.isNotEmpty ? 1.0 : 0.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.15)),
                          ),
                          child: Text(
                            _latestMessage!.text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _latestMessage!.isUser
                                  ? const Color(0xFF94A3B8)
                                  : Colors.white,
                              fontSize: 16,
                              fontWeight: _latestMessage!.isUser
                                  ? FontWeight.normal
                                  : FontWeight.w600,
                              height: 1.4,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),

                  // 3b. Action Confirmation Modal Banner
                  if (client.pendingConfirmation != null)
                    Positioned(
                      bottom: 96,
                      left: 24,
                      right: 24,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF0F172A).withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.amberAccent.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.amberAccent.withValues(alpha: 0.18),
                              blurRadius: 18,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Authorize: ${client.pendingConfirmation!.name.replaceAll('_', ' ').toUpperCase()}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    backgroundColor:
                                        Colors.redAccent.withValues(alpha: 0.2),
                                    foregroundColor: Colors.redAccent,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon:
                                      const Icon(Icons.close_rounded, size: 18),
                                  label: const Text('Cancel'),
                                  onPressed: () => client.confirmTool(
                                      client.pendingConfirmation!, false),
                                ),
                                const SizedBox(width: 16),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon:
                                      const Icon(Icons.check_rounded, size: 18),
                                  label: const Text('Confirm'),
                                  onPressed: () => client.confirmTool(
                                      client.pendingConfirmation!, true),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 4. Bottom Minimal Controls Pill
                  Positioned(
                    bottom: 28,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              isMuted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              color: isMuted ? Colors.redAccent : Colors.white,
                              size: 24,
                            ),
                            onPressed: () => client.setMuted(!isMuted),
                          ),
                          const SizedBox(width: 14),
                          if (isSpeaking)
                            IconButton(
                              icon: const Icon(Icons.stop_circle_rounded,
                                  color: Colors.amberAccent, size: 28),
                              onPressed: () => client.interrupt(),
                            )
                          else
                            IconButton(
                              icon: const Icon(Icons.call_end_rounded,
                                  color: Colors.redAccent, size: 24),
                              onPressed: () {
                                client.disconnect();
                                widget.onClose?.call();
                              },
                            ),
                        ],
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
