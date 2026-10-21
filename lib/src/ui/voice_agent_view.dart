import 'dart:async';
import 'package:flutter/material.dart';

import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_client.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';
import 'voice_agent_orb.dart';
import 'voice_waveform.dart';

/// A full-featured, turnkey interactive UI view for real-time Voice Agent conversations
/// with dynamic action tool execution cards and confirmation dialogs.
class VoiceAgentView extends StatefulWidget {
  /// The reactive voice agent client controller.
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
  StreamSubscription? _toolCallSub;
  StreamSubscription? _toolResultSub;

  VoiceAgentMessage? _latestMessage;
  String? _lastExecutedAction;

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

    _toolCallSub = widget.controller.toolCallStream.listen((call) {
      if (mounted) {
        setState(() {
          _lastExecutedAction = 'Executing ${call.name}...';
        });
      }
    });

    _toolResultSub = widget.controller.toolResultStream.listen((res) {
      if (mounted) {
        setState(() {
          _lastExecutedAction = res.isSuccess
              ? 'Completed ${res.name}'
              : 'Failed: ${res.error ?? "error"}';
        });
        // Clear after 3 seconds
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _lastExecutedAction = null);
        });
      }
    });
  }

  @override
  void dispose() {
    _transcriptSub?.cancel();
    _toolCallSub?.cancel();
    _toolResultSub?.cancel();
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

  Widget _buildConfirmationCard(
      VoiceAgentClient client, VoiceAgentToolCall call) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.amber.shade400, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: 0.2),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined,
                  color: Colors.amber.shade400, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Authorize Action: ${call.name}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Arguments: ${call.arguments}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => client.confirmTool(call, false),
                child: const Text('Cancel',
                    style: TextStyle(color: Colors.redAccent)),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade600),
                onPressed: () => client.confirmTool(call, true),
                child: const Text('Confirm',
                    style: TextStyle(
                        color: Colors.black, fontWeight: FontWeight.bold)),
              ),
            ],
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
        final pending = client.pendingConfirmation;

        return Container(
          decoration: widget.backgroundDecoration ??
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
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
                        onPressed: widget.onClose ??
                            () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),

                // Action Notification Badge
                if (_lastExecutedAction != null)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color:
                              const Color(0xFF38BDF8).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.flash_on,
                            color: Color(0xFF38BDF8), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          _lastExecutedAction!,
                          style: const TextStyle(
                              color: Color(0xFF38BDF8),
                              fontSize: 12,
                              fontWeight: FontWeight.w600),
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

                // 4. Pending Confirmation Card or Subtitle Bubble
                if (pending != null)
                  _buildConfirmationCard(client, pending)
                else if (widget.showTranscripts && _latestMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: _latestMessage!.text.isNotEmpty ? 1.0 : 0.0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12)),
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
