import 'package:flutter/foundation.dart';

/// The role of a message participant in a voice conversation.
enum VoiceRole {
  /// The local human user.
  user,

  /// The conversational AI assistant.
  assistant,

  /// System-level notices or events.
  system,
}

/// A transcript or conversational message received during a voice session.
@immutable
class VoiceAgentMessage {
  /// Unique identifier for this message.
  final String id;

  /// The author role (user, assistant, system).
  final VoiceRole role;

  /// The textual transcription or reply.
  final String text;

  /// Timestamp when the message was recorded or received.
  final DateTime timestamp;

  /// Whether this is a finalized transcription or an interim streaming partial.
  final bool isFinal;

  /// Optional arbitrary metadata payload attached by backend.
  final Map<String, dynamic>? metadata;

  /// Creates a new [VoiceAgentMessage].
  const VoiceAgentMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.timestamp,
    this.isFinal = true,
    this.metadata,
  });

  /// Whether this message originated from the local user.
  bool get isUser => role == VoiceRole.user;

  /// Whether this message originated from the AI agent.
  bool get isAssistant => role == VoiceRole.assistant;

  /// Copies this message with modified properties.
  VoiceAgentMessage copyWith({
    String? id,
    VoiceRole? role,
    String? text,
    DateTime? timestamp,
    bool? isFinal,
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      isFinal: isFinal ?? this.isFinal,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  String toString() =>
      'VoiceAgentMessage(role: $role, text: "$text", isFinal: $isFinal)';
}
