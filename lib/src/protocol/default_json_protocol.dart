import 'dart:convert';
import 'dart:typed_data';

import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import '../core/voice_agent_state.dart';
import 'voice_agent_protocol.dart';

/// Standard JSON-based communication protocol used by most modern Voice Agent backends.
///
/// Supports JSON text frames for events and transcripts, tool calls, and binary/base64 for audio.
class DefaultJsonProtocol extends VoiceAgentProtocol {
  /// Whether to transmit audio chunks as raw binary frames (true) or base64 strings (false).
  final bool sendBinaryAudio;

  const DefaultJsonProtocol({this.sendBinaryAudio = true});

  @override
  dynamic formatHandshake(VoiceAgentConfig config) {
    final payload = <String, dynamic>{
      'type': 'session.init',
      'audio_config': config.audioConfig.toMap(),
      if (config.tools.isNotEmpty)
        'tools': config.tools.map((t) => t.toFunctionSchema()).toList(),
      if (config.metadata != null) 'metadata': config.metadata,
    };

    if (config.initialPayload != null) {
      payload.addAll(config.initialPayload!);
    }

    return jsonEncode(payload);
  }

  @override
  dynamic formatAudioChunk(List<int> pcmBytes) {
    if (sendBinaryAudio) {
      return Uint8List.fromList(pcmBytes);
    }
    return jsonEncode({
      'type': 'audio.chunk',
      'data': base64Encode(pcmBytes),
    });
  }

  @override
  dynamic formatInterrupt() {
    return jsonEncode({'type': 'session.interrupt'});
  }

  @override
  dynamic formatPing() {
    return jsonEncode(
        {'type': 'ping', 'timestamp': DateTime.now().millisecondsSinceEpoch});
  }

  @override
  dynamic formatTextMessage(String text) {
    return jsonEncode({'type': 'user.text', 'text': text});
  }

  @override
  dynamic formatToolResult(VoiceAgentToolResult result) {
    return jsonEncode({
      'type': 'tool_result',
      'tool_call_id': result.toolCallId,
      'name': result.name,
      'result': result.result,
      'is_success': result.isSuccess,
      if (result.error != null) 'error': result.error,
    });
  }

  @override
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage) {
    // 1. Raw binary audio frame
    if (rawMessage is List<int>) {
      return IncomingAudioEvent(rawMessage);
    }

    if (rawMessage is! String) return null;

    try {
      final decoded = jsonDecode(rawMessage);
      if (decoded is! Map<String, dynamic>) return null;

      final type = decoded['type'] ?? decoded['event'] ?? '';

      switch (type.toString().toLowerCase()) {
        case 'transcript':
        case 'transcription':
        case 'text':
        case 'message':
          final roleStr =
              decoded['role']?.toString().toLowerCase() ?? 'assistant';
          final role = roleStr == 'user'
              ? VoiceRole.user
              : roleStr == 'system'
                  ? VoiceRole.system
                  : VoiceRole.assistant;

          return IncomingTranscriptEvent(
            VoiceAgentMessage(
              id: decoded['id']?.toString() ??
                  DateTime.now().microsecondsSinceEpoch.toString(),
              role: role,
              text: decoded['text'] ?? decoded['content'] ?? '',
              timestamp: DateTime.now(),
              isFinal: decoded['is_final'] ?? decoded['final'] ?? true,
              metadata: decoded['metadata'] is Map<String, dynamic>
                  ? decoded['metadata'] as Map<String, dynamic>
                  : null,
            ),
          );

        case 'tool_call':
        case 'function_call':
        case 'call_tool':
          final name = decoded['name'] ?? decoded['function']?['name'] ?? '';
          final rawArgs =
              decoded['arguments'] ?? decoded['function']?['arguments'] ?? {};
          Map<String, dynamic> parsedArgs = {};
          if (rawArgs is Map<String, dynamic>) {
            parsedArgs = rawArgs;
          } else if (rawArgs is String && rawArgs.isNotEmpty) {
            try {
              parsedArgs = jsonDecode(rawArgs);
            } catch (_) {}
          }

          return IncomingToolCallEvent(
            VoiceAgentToolCall(
              id: decoded['id']?.toString() ??
                  DateTime.now().millisecondsSinceEpoch.toString(),
              name: name.toString(),
              arguments: parsedArgs,
            ),
          );

        case 'state':
        case 'agent_state':
          final stateStr = decoded['state']?.toString().toLowerCase() ?? '';
          VoiceAgentState? mappedState;
          for (final s in VoiceAgentState.values) {
            if (s.name.toLowerCase() == stateStr) {
              mappedState = s;
              break;
            }
          }
          if (mappedState != null) {
            return IncomingStateEvent(mappedState);
          }
          break;

        case 'audio':
        case 'audio_chunk':
          final data = decoded['data'] ?? decoded['audio'];
          if (data is String && data.isNotEmpty) {
            return IncomingAudioEvent(base64Decode(data));
          }
          break;

        case 'error':
          return IncomingErrorEvent(
            decoded['message']?.toString() ?? 'Unknown server error',
            decoded['details'],
          );

        default:
          return IncomingCustomEvent(type.toString(), decoded);
      }
    } catch (_) {
      // Ignore unparseable
    }

    return null;
  }
}
