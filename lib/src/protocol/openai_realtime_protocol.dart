import 'dart:convert';

import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import 'voice_agent_protocol.dart';

/// Protocol adapter for the OpenAI Realtime API over WebSocket.
///
/// Runs the session in text mode: the device recognizes speech, the model
/// replies with text and tool calls, and the device speaks the reply.
class OpenAIRealtimeProtocol extends VoiceAgentProtocol {
  /// System instructions for the session.
  final String? instructions;

  /// Output modality requested from the model: `text` or `audio`.
  final String outputModality;

  final Map<String, String> _partialText = {};
  int _pendingToolCalls = 0;

  /// Creates an [OpenAIRealtimeProtocol].
  OpenAIRealtimeProtocol({this.instructions, this.outputModality = 'text'});

  @override
  bool get modelRespondsToToolResults => true;

  @override
  dynamic formatHandshake(VoiceAgentConfig config) {
    return jsonEncode({
      'type': 'session.update',
      'session': {
        'type': 'realtime',
        'output_modalities': [outputModality],
        if (instructions != null) 'instructions': instructions,
        if (config.tools.isNotEmpty) ...{
          'tools': config.tools
              .map((t) => {
                    'type': 'function',
                    'name': t.name,
                    'description': t.description,
                    'parameters': t.parameters,
                  })
              .toList(),
          'tool_choice': 'auto',
        },
      },
    });
  }

  @override
  dynamic formatAudioChunk(List<int> pcmBytes) {
    return jsonEncode({
      'type': 'input_audio_buffer.append',
      'audio': base64Encode(pcmBytes),
    });
  }

  @override
  dynamic formatInterrupt() => jsonEncode({'type': 'response.cancel'});

  @override
  dynamic formatPing() => null;

  @override
  dynamic formatTextMessage(String text) {
    return [
      jsonEncode({
        'type': 'conversation.item.create',
        'item': {
          'type': 'message',
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': text},
          ],
        },
      }),
      jsonEncode({'type': 'response.create'}),
    ];
  }

  @override
  dynamic formatToolResult(VoiceAgentToolResult result) {
    final output = jsonEncode({
      'type': 'conversation.item.create',
      'item': {
        'type': 'function_call_output',
        'call_id': result.toolCallId,
        'output': result.isSuccess
            ? (result.result?.toString() ?? 'Success')
            : 'Error: ${result.error}',
      },
    });
    if (_pendingToolCalls > 0) _pendingToolCalls--;
    // Only ask for a new response once every call from the last response is answered.
    if (_pendingToolCalls > 0) return output;
    return [
      output,
      jsonEncode({'type': 'response.create'})
    ];
  }

  @override
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage) {
    final events = parseIncomingAll(rawMessage);
    return events.isEmpty ? null : events.first;
  }

  @override
  List<VoiceAgentIncomingEvent> parseIncomingAll(dynamic rawMessage) {
    if (rawMessage is! String) return const [];
    final Map<String, dynamic> event;
    try {
      event = jsonDecode(rawMessage) as Map<String, dynamic>;
    } catch (_) {
      return const [];
    }

    final type = event['type']?.toString() ?? '';
    switch (type) {
      case 'response.output_text.delta':
      case 'response.output_audio_transcript.delta':
        final id = event['item_id']?.toString() ?? 'openai_response';
        final text = (_partialText[id] ?? '') + (event['delta'] ?? '');
        _partialText[id] = text;
        return [_transcript(id, text, isFinal: false)];

      case 'response.output_text.done':
      case 'response.output_audio_transcript.done':
        final id = event['item_id']?.toString() ?? 'openai_response';
        final text = event['text'] ?? event['transcript'] ?? _partialText[id];
        _partialText.remove(id);
        return [_transcript(id, text?.toString() ?? '', isFinal: true)];

      case 'response.output_audio.delta':
        final data = event['delta'];
        if (data is String && data.isNotEmpty) {
          return [IncomingAudioEvent(base64Decode(data))];
        }
        return const [];

      case 'conversation.item.input_audio_transcription.completed':
        return [
          IncomingTranscriptEvent(VoiceAgentMessage(
            id: event['item_id']?.toString() ?? 'openai_user',
            role: VoiceRole.user,
            text: event['transcript']?.toString() ?? '',
            timestamp: DateTime.now(),
          )),
        ];

      case 'input_audio_buffer.speech_started':
        return const [IncomingInterruptedEvent()];

      case 'response.done':
        // Tool calls are dispatched once the response has finished, so the
        // follow-up response.create never collides with an active response.
        final output = (event['response']?['output'] as List?) ?? const [];
        final calls = output
            .whereType<Map<String, dynamic>>()
            .where((item) => item['type'] == 'function_call')
            .map((item) => IncomingToolCallEvent(VoiceAgentToolCall(
                  id: item['call_id']?.toString() ?? '',
                  name: item['name']?.toString() ?? '',
                  arguments: _decodeArguments(item['arguments']),
                )))
            .toList();
        _pendingToolCalls = calls.length;
        return calls;

      case 'error':
        final error = event['error'];
        return [
          IncomingErrorEvent(
            error is Map
                ? error['message']?.toString() ?? 'OpenAI error'
                : '$error',
            error,
          ),
        ];

      default:
        return [IncomingCustomEvent(type, event)];
    }
  }

  IncomingTranscriptEvent _transcript(String id, String text,
      {required bool isFinal}) {
    return IncomingTranscriptEvent(VoiceAgentMessage(
      id: id,
      role: VoiceRole.assistant,
      text: text,
      timestamp: DateTime.now(),
      isFinal: isFinal,
    ));
  }

  static Map<String, dynamic> _decodeArguments(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        return jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    return {};
  }
}
