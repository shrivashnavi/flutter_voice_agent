import 'dart:async';

import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';
import 'voice_agent_orb.dart';
import 'voice_waveform.dart';

/// A full-featured, turnkey interactive UI view for real-time Voice Agent conversations.
class VoiceAgentView extends StatefulWidget {
  /// The headless voice agent client controller.
  final VoiceAgentClient controller;

  /// Optional custom title displayed at the top. Defaults to "Voice Assistant".
  final String title;

  /// Whether to display live streaming subtitles / speech bubbles. Defaults to true.
  final bool showTranscripts;

  /// Callback when the user taps the close / end session button.
  final VoidCallback? onClose;

  /// Background color or gradient decoration. Defaults to dark modern aesthetic.
  final BoxDecoration? backgroundDecoration;

  /// Creates a [VoiceAgentView].
  const VoiceAgentView({
    super.key,
    required this.controller,
    this.title = 'Voice Assistant',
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
      if (mounted) {
        setState(() {
          _latestMessage = msg;
        });
      }
    });
  }

  @override
  void dispose() {
    _transcriptSub?.cancel();
    super.dispose();
  }

  Widget _buildStateBadge(VoiceAgentState state) {
    Color badgeColor;
    switch (state) {
      case VoiceAgentState.listening:
        badgeColor = const Color(0xFF10B981);
        break;
      case VoiceAgentState.speaking:
        badgeColor = const Color(0xFF8B5CF6);
        break;
      case VoiceAgentState.thinking:
        badgeColor = const Color(0xFFF59E0B);
        break;
      case VoiceAgentState.connecting:
        badgeColor = const Color(0xFF6366F1);
        break;
      case VoiceAgentState.error:
        badgeColor = const Color(0xFFEF4444);
        break;
      default:
        badgeColor = Colors.grey;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            state.displayLabel,
            style: TextStyle(
              color: badgeColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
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

        return Container(
          decoration:
              widget.backgroundDecoration ??
              const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF020617)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
          child: SafeArea(
            child: Column(
              children: [
                // 1. Top Header Bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      _buildStateBadge(state),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed:
                            widget.onClose ??
                            () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),

                const Spacer(flex: 1),

                // 2. Central Animated Glowing Orb
                Center(
                  child: VoiceAgentOrb(
                    controller: client,
                    size: 220,
                    onTap: () {
                      if (state == VoiceAgentState.speaking) {
                        client.interrupt();
                      }
                    },
                  ),
                ),

                const SizedBox(height: 24),

                // 3. Audio Waveform
                VoiceWaveformVisualizer(
                  audioLevel: client.currentAudioLevel,
                  isPlaying: state.isAudioActive,
                  height: 32,
                  color: Colors.white.withValues(alpha: 0.8),
                ),

                const Spacer(flex: 1),

                // 4. Subtitle / Transcript Bubble
                if (widget.showTranscripts && _latestMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: _latestMessage!.text.isNotEmpty ? 1.0 : 0.0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Text(
                          _latestMessage!.text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.4,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),

                const SizedBox(height: 30),

                // 5. Controls Dock
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Mute Button
                      FloatingActionButton(
                        heroTag: 'voice_agent_mute',
                        elevation: 0,
                        backgroundColor: isMuted
                            ? Colors.redAccent
                            : Colors.white.withValues(alpha: 0.15),
                        onPressed: () => client.setMuted(!isMuted),
                        child: Icon(
                          isMuted ? Icons.mic_off : Icons.mic,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 24),

                      // Interruption / Tap to Interrupt Button
                      if (state == VoiceAgentState.speaking) ...[
                        FloatingActionButton(
                          heroTag: 'voice_agent_interrupt',
                          elevation: 0,
                          backgroundColor: Colors.amber.shade700,
                          onPressed: () => client.interrupt(),
                          child: const Icon(Icons.stop, color: Colors.white),
                        ),
                        const SizedBox(width: 24),
                      ],

                      // End Session / Disconnect Button
                      FloatingActionButton(
                        heroTag: 'voice_agent_disconnect',
                        elevation: 0,
                        backgroundColor: Colors.red.shade600,
                        onPressed: () {
                          client.disconnect();
                          widget.onClose?.call();
                        },
                        child: const Icon(Icons.call_end, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
