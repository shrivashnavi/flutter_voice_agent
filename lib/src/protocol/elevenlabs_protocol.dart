import 'dart:convert';

import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import 'voice_agent_protocol.dart';

/// Protocol adapter for ElevenLabs Agents (Conversational AI) over WebSocket.
///
/// Client tools must also be declared on the agent in the ElevenLabs
/// dashboard with the same names as your [VoiceAgentTool]s.
class ElevenLabsProtocol extends VoiceAgentProtocol {
  /// Optional `conversation_config_override` sent when the session starts.
  final Map<String, dynamic>? conversationConfigOverride;

  /// Optional dynamic variables injected into the agent prompt.
  final Map<String, dynamic>? dynamicVariables;

  /// Creates an [ElevenLabsProtocol].
  const ElevenLabsProtocol({
    this.conversationConfigOverride,
    this.dynamicVariables,
  });

  @override
  bool get modelRespondsToToolResults => true;

  @override
  dynamic formatHandshake(VoiceAgentConfig config) {
    return jsonEncode({
      'type': 'conversation_initiation_client_data',
      if (conversationConfigOverride != null)
        'conversation_config_override': conversationConfigOverride,
      if (dynamicVariables != null) 'dynamic_variables': dynamicVariables,
    });
  }

  @override
  dynamic formatAudioChunk(List<int> pcmBytes) {
    return jsonEncode({'user_audio_chunk': base64Encode(pcmBytes)});
  }

  @override
  dynamic formatInterrupt() => null;

  @override
  dynamic formatPing() => null;

  @override
  dynamic formatTextMessage(String text) {
    return jsonEncode({'type': 'user_message', 'text': text});
  }

  @override
  dynamic formatToolResult(VoiceAgentToolResult result) {
    return jsonEncode({
      'type': 'client_tool_result',
      'tool_call_id': result.toolCallId,
      'result': result.isSuccess
          ? (result.result?.toString() ?? 'Success')
          : (result.error ?? 'Error'),
      'is_error': !result.isSuccess,
    });
  }

  @override
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage) {
    if (rawMessage is! String) return null;
    final Map<String, dynamic> event;
    try {
      event = jsonDecode(rawMessage) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }

    final type = event['type']?.toString() ?? '';
    switch (type) {
      case 'ping':
        return IncomingPingEvent(jsonEncode({
          'type': 'pong',
          'event_id': event['ping_event']?['event_id'],
        }));

      case 'agent_response':
        final body = event['agent_response_event'] as Map? ?? const {};
        return IncomingTranscriptEvent(VoiceAgentMessage(
          id: body['event_id']?.toString() ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: body['agent_response']?.toString() ?? '',
          timestamp: DateTime.now(),
        ));

      case 'user_transcript':
        final body = event['user_transcription_event'] as Map? ?? const {};
        return IncomingTranscriptEvent(VoiceAgentMessage(
          id: body['event_id']?.toString() ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.user,
          text: body['user_transcript']?.toString() ?? '',
          timestamp: DateTime.now(),
        ));

      case 'audio':
        final data = event['audio_event']?['audio_base_64'];
        if (data is String && data.isNotEmpty) {
          return IncomingAudioEvent(base64Decode(data));
        }
        return null;

      case 'client_tool_call':
        final call = event['client_tool_call'] as Map? ?? const {};
        final params = call['parameters'];
        return IncomingToolCallEvent(VoiceAgentToolCall(
          id: call['tool_call_id']?.toString() ?? '',
          name: call['tool_name']?.toString() ?? '',
          arguments: params is Map<String, dynamic> ? params : {},
        ));

      case 'interruption':
        return const IncomingInterruptedEvent();

      case 'error':
        return IncomingErrorEvent(
            event['message']?.toString() ?? 'ElevenLabs error', event);

      default:
        return IncomingCustomEvent(type, event);
    }
  }
}
