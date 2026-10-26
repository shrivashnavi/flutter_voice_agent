import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';

/// Base class for events emitted by parsing raw server network messages.
abstract class VoiceAgentIncomingEvent {
  /// Creates a [VoiceAgentIncomingEvent].
  const VoiceAgentIncomingEvent();
}

/// An incoming transcript event (user or assistant speech-to-text).
///
/// Streaming providers emit several events for one reply with the same
/// [VoiceAgentMessage.id] and `isFinal: false`, followed by a final one.
class IncomingTranscriptEvent extends VoiceAgentIncomingEvent {
  /// The transcribed message.
  final VoiceAgentMessage message;

  /// Creates an [IncomingTranscriptEvent].
  const IncomingTranscriptEvent(this.message);
}

/// An explicit remote state change request from the server.
class IncomingStateEvent extends VoiceAgentIncomingEvent {
  /// The state the server asks the client to enter.
  final VoiceAgentState state;

  /// Creates an [IncomingStateEvent].
  const IncomingStateEvent(this.state);
}

/// Incoming synthesized audio data (PCM/Opus/MP3).
class IncomingAudioEvent extends VoiceAgentIncomingEvent {
  /// Raw audio bytes.
  final List<int> audioBytes;

  /// Creates an [IncomingAudioEvent].
  const IncomingAudioEvent(this.audioBytes);
}

/// Server-side request for the client to execute a function/tool action on device.
class IncomingToolCallEvent extends VoiceAgentIncomingEvent {
  /// The requested tool invocation.
  final VoiceAgentToolCall toolCall;

  /// Creates an [IncomingToolCallEvent].
  const IncomingToolCallEvent(this.toolCall);
}

/// The server detected that the user started speaking or cancelled the
/// current reply, so any local speech playback should stop.
class IncomingInterruptedEvent extends VoiceAgentIncomingEvent {
  /// Creates an [IncomingInterruptedEvent].
  const IncomingInterruptedEvent();
}

/// A server keep-alive ping that must be answered with [reply].
class IncomingPingEvent extends VoiceAgentIncomingEvent {
  /// The frame to send back to the server, or null if no reply is needed.
  final dynamic reply;

  /// Creates an [IncomingPingEvent].
  const IncomingPingEvent([this.reply]);
}

/// Server-side error event.
class IncomingErrorEvent extends VoiceAgentIncomingEvent {
  /// Human-readable error message.
  final String message;

  /// Raw error details from the server, if any.
  final dynamic details;

  /// Creates an [IncomingErrorEvent].
  const IncomingErrorEvent(this.message, [this.details]);
}

/// Generic custom event for application-specific message types.
class IncomingCustomEvent extends VoiceAgentIncomingEvent {
  /// The event type identifier sent by the server.
  final String eventType;

  /// The decoded event payload.
  final dynamic payload;

  /// Creates an [IncomingCustomEvent].
  const IncomingCustomEvent(this.eventType, this.payload);
}

/// Abstract contract for encoding outgoing and decoding incoming Voice Agent messages.
///
/// Every `format*` method returns a single WebSocket frame (a `String` or
/// binary `List<int>`), `null` to send nothing, or a `List` of frames to send
/// several messages in order.
abstract class VoiceAgentProtocol {
  /// Creates a [VoiceAgentProtocol].
  const VoiceAgentProtocol();

  /// Whether the remote model speaks its own reply after receiving a tool
  /// result. When true, the client does not read raw tool output aloud.
  bool get modelRespondsToToolResults => false;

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

  /// Formats a tool execution output to return to the server.
  dynamic formatToolResult(VoiceAgentToolResult result) => null;

  /// Parses an incoming WebSocket network message (string or binary bytes) into an event.
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage);

  /// Parses an incoming message that may carry several events (for example
  /// multiple tool calls). Defaults to wrapping [parseIncoming].
  List<VoiceAgentIncomingEvent> parseIncomingAll(dynamic rawMessage) {
    final event = parseIncoming(rawMessage);
    return event == null ? const [] : [event];
  }
}
