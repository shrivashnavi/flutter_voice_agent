import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';

/// Base class for events emitted by parsing raw server network messages.
abstract class VoiceAgentIncomingEvent {
  const VoiceAgentIncomingEvent();
}

/// An incoming transcript event (user or assistant speech-to-text).
class IncomingTranscriptEvent extends VoiceAgentIncomingEvent {
  final VoiceAgentMessage message;
  const IncomingTranscriptEvent(this.message);
}

/// An explicit remote state change request from the server.
class IncomingStateEvent extends VoiceAgentIncomingEvent {
  final VoiceAgentState state;
  const IncomingStateEvent(this.state);
}

/// Incoming synthesized audio data (PCM/Opus/MP3).
class IncomingAudioEvent extends VoiceAgentIncomingEvent {
  final List<int> audioBytes;
  const IncomingAudioEvent(this.audioBytes);
}

/// Server-side error event.
class IncomingErrorEvent extends VoiceAgentIncomingEvent {
  final String message;
  final dynamic details;
  const IncomingErrorEvent(this.message, [this.details]);
}

/// Generic custom event for application-specific message types.
class IncomingCustomEvent extends VoiceAgentIncomingEvent {
  final String eventType;
  final dynamic payload;
  const IncomingCustomEvent(this.eventType, this.payload);
}

/// Abstract contract for encoding outgoing and decoding incoming Voice Agent messages.
///
/// Implement this interface if you have a custom proprietary backend schema.
abstract class VoiceAgentProtocol {
  const VoiceAgentProtocol();

  /// Formats the initial handshake payload sent immediately after opening the connection.
  dynamic formatHandshake(VoiceAgentConfig config);

  /// Formats outgoing raw audio frames recorded from the microphone.
  dynamic formatAudioChunk(List<int> pcmBytes);

  /// Formats an interruption (barge-in) message sent when the user begins speaking.
  dynamic formatInterrupt();

  /// Formats a keep-alive ping frame.
  dynamic formatPing();

  /// Formats an outgoing user text message (if typing or sending prompt).
  dynamic formatTextMessage(String text);

  /// Parses an incoming WebSocket network message (string or binary bytes) into an event.
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage);
}
