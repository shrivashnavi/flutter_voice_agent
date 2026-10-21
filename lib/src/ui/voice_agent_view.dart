import 'dart:async';
import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';
import 'voice_agent_orb.dart';

/// A sleek, minimalist voice agent screen inspired by Gemini Live and Claude Voice.
///
/// Clean, immersive, distraction-free: just the organic fluid voice bubble,
/// live subtle typography, and minimal glass controls.
class VoiceAgentView extends StatefulWidget {
  /// The reactive voice client controller.
  final VoiceAgentClient controller;

  /// Optional custom title (e.g. "Gemini", "Claude", "Assistant").
  final String? title;

  /// Whether to show live subtitle transcripts. Defaults to true.
  final bool showTranscripts;

  /// Callback when user closes or exits the session.
  final VoidCallback? onClose;

  /// Custom background decoration (defaults to deep OLED black/navy).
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

  @override
  Widget build(BuildContext context) {
    final client = widget.controller;

    return AnimatedBuilder(
      animation: client,
      builder: (context, _) {
        final state = client.state;
        final isMuted = client.isMuted;
        final isSpeaking = state == VoiceAgentState.speaking;
        final isListening = state == VoiceAgentState.listening;

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Container(
            decoration: widget.backgroundDecoration ??
                const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.1,
                    colors: [
                      Color(0xFF0F172A), // Deep indigo navy center glow
                      Color(0xFF030712), // Deep OLED black
                    ],
                  ),
                ),
            child: SafeArea(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 1. Top Bar: Minimal Status Pill & Close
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: state == VoiceAgentState.listening
                                      ? const Color(0xFF10B981)
                                      : state == VoiceAgentState.speaking
                                          ? const Color(0xFF8B5CF6)
                                          : const Color(0xFF38BDF8),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                state.displayLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close,
                              color: Colors.white60, size: 22),
                          onPressed: widget.onClose ??
                              () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                  ),

                  // 2. Center: The Mesmerizing Fluid Bubble (Gemini/Claude style)
                  Center(
                    child: VoiceAgentOrb(
                      controller: client,
                      size: 260,
                      onTap: () {
                        if (isSpeaking) {
                          client.interrupt();
                        } else if (!isListening) {
                          client.sendText('Hello, what can you do?');
                        }
                      },
                    ),
                  ),

                  // 3. Subtitles: Clean, elegant typography fading in
                  if (widget.showTranscripts &&
                      _latestMessage != null &&
                      _latestMessage!.text.isNotEmpty)
                    Positioned(
                      bottom: 120,
                      left: 32,
                      right: 32,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        opacity: _latestMessage!.text.isNotEmpty ? 1.0 : 0.0,
                        child: Text(
                          _latestMessage!.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _latestMessage!.isUser
                                ? Colors.white70
                                : Colors.white,
                            fontSize: 18,
                            fontWeight: _latestMessage!.isUser
                                ? FontWeight.normal
                                : FontWeight.w500,
                            height: 1.4,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),

                  // 4. Bottom Controls: Minimalist Frosted Glass Pill
                  Positioned(
                    bottom: 32,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 20,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Mute Toggle
                          IconButton(
                            icon: Icon(
                              isMuted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              color: isMuted ? Colors.redAccent : Colors.white,
                              size: 26,
                            ),
                            onPressed: () => client.setMuted(!isMuted),
                          ),
                          const SizedBox(width: 16),
                          // Tap to Interrupt or End
                          if (isSpeaking)
                            IconButton(
                              icon: const Icon(
                                  Icons.pause_circle_filled_rounded,
                                  color: Colors.amberAccent,
                                  size: 28),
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
