/// Represents the reactive state of a real-time Voice Agent.
enum VoiceAgentState {
  /// The agent is disconnected from the backend.
  disconnected,

  /// Connecting or negotiating handshake with the backend.
  connecting,

  /// Connected, ready, and awaiting user activation.
  idle,

  /// Actively capturing and transmitting user speech.
  listening,

  /// Backend is processing user query / waiting for LLM completion.
  thinking,

  /// Playing real-time synthesized voice output from the agent.
  speaking,

  /// AI speech was interrupted by the user (barge-in).
  interrupted,

  /// Encountered a network, authorization, or streaming error.
  error,
}

/// Helper extension methods for [VoiceAgentState].
extension VoiceAgentStateExtension on VoiceAgentState {
  /// True if the agent is in any connected or active state.
  bool get isConnected =>
      this != VoiceAgentState.disconnected &&
      this != VoiceAgentState.connecting;

  /// True if audio is actively flowing (user speaking or AI speaking).
  bool get isAudioActive =>
      this == VoiceAgentState.listening || this == VoiceAgentState.speaking;

  /// A human-friendly display label for this state.
  String get displayLabel {
    switch (this) {
      case VoiceAgentState.disconnected:
        return 'Disconnected';
      case VoiceAgentState.connecting:
        return 'Connecting...';
      case VoiceAgentState.idle:
        return 'Ready';
      case VoiceAgentState.listening:
        return 'Listening...';
      case VoiceAgentState.thinking:
        return 'Thinking...';
      case VoiceAgentState.speaking:
        return 'Speaking...';
      case VoiceAgentState.interrupted:
        return 'Interrupted';
      case VoiceAgentState.error:
        return 'Connection Error';
    }
  }
}
