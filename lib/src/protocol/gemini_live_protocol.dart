import 'dart:convert';

import '../agent/voice_agent_tool.dart';
import '../core/voice_agent_config.dart';
import '../core/voice_agent_message.dart';
import 'voice_agent_protocol.dart';

/// Protocol adapter for the Google Gemini Live API (BidiGenerateContent).
///
/// Live models answer in audio, so the reply text is taken from the output
/// audio transcription and the raw audio is exposed on the incoming audio stream.
class GeminiLiveProtocol extends VoiceAgentProtocol {
  /// Gemini model name without the `models/` prefix.
  final String model;

  /// System instructions for the session.
  final String? instructions;

  /// Sample rate of PCM audio sent with [formatAudioChunk].
  final int inputSampleRate;

  String _turnText = '';
  String _userText = '';
  int _turnCount = 0;

  /// Creates a [GeminiLiveProtocol].
  GeminiLiveProtocol({
    required this.model,
    this.instructions,
    this.inputSampleRate = 16000,
  });

  @override
  bool get modelRespondsToToolResults => true;

  @override
  dynamic formatHandshake(VoiceAgentConfig config) {
    return jsonEncode({
      'setup': {
        'model': model.startsWith('models/') ? model : 'models/$model',
        'generationConfig': {
          'responseModalities': ['AUDIO'],
        },
        'outputAudioTranscription': {},
        'inputAudioTranscription': {},
        if (instructions != null)
          'systemInstruction': {
            'parts': [
              {'text': instructions},
            ],
          },
        if (config.tools.isNotEmpty)
          'tools': [
            {
              'functionDeclarations': config.tools
                  .map((t) => {
                        'name': t.name,
                        'description': t.description,
                        'parameters': t.parameters,
                      })
                  .toList(),
            },
          ],
      },
    });
  }

  @override
  dynamic formatAudioChunk(List<int> pcmBytes) {
    return jsonEncode({
      'realtimeInput': {
        'audio': {
          'data': base64Encode(pcmBytes),
          'mimeType': 'audio/pcm;rate=$inputSampleRate',
        },
      },
    });
  }

  @override
  dynamic formatInterrupt() => null;

  @override
  dynamic formatPing() => null;

  @override
  dynamic formatTextMessage(String text) {
    return jsonEncode({
      'realtimeInput': {'text': text},
    });
  }

  @override
  dynamic formatToolResult(VoiceAgentToolResult result) {
    return jsonEncode({
      'toolResponse': {
        'functionResponses': [
          {
            'id': result.toolCallId,
            'name': result.name,
            'response': result.isSuccess
                ? {'result': result.result?.toString() ?? 'Success'}
                : {'error': result.error},
          },
        ],
      },
    });
  }

  @override
  VoiceAgentIncomingEvent? parseIncoming(dynamic rawMessage) {
    final events = parseIncomingAll(rawMessage);
    return events.isEmpty ? null : events.first;
  }

  @override
  List<VoiceAgentIncomingEvent> parseIncomingAll(dynamic rawMessage) {
    // Gemini sends JSON in binary frames as well as text frames.
    final String raw;
    if (rawMessage is String) {
      raw = rawMessage;
    } else if (rawMessage is List<int>) {
      raw = utf8.decode(rawMessage, allowMalformed: true);
    } else {
      return const [];
    }

    final Map<String, dynamic> message;
    try {
      message = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return const [];
    }

    final events = <VoiceAgentIncomingEvent>[];

    final toolCall = message['toolCall'];
    if (toolCall is Map) {
      for (final call in (toolCall['functionCalls'] as List? ?? const [])) {
        if (call is! Map) continue;
        final args = call['args'];
        events.add(IncomingToolCallEvent(VoiceAgentToolCall(
          id: call['id']?.toString() ?? '',
          name: call['name']?.toString() ?? '',
          arguments: args is Map<String, dynamic> ? args : {},
        )));
      }
    }

    final content = message['serverContent'];
    if (content is Map) {
      if (content['interrupted'] == true) {
        _turnText = '';
        events.add(const IncomingInterruptedEvent());
      }

      final input = content['inputTranscription']?['text'];
      if (input is String && input.isNotEmpty) {
        _userText += input;
        events.add(IncomingTranscriptEvent(VoiceAgentMessage(
          id: 'gemini_user_$_turnCount',
          role: VoiceRole.user,
          text: _userText,
          timestamp: DateTime.now(),
          isFinal: false,
        )));
      }

      final parts = content['modelTurn']?['parts'] as List? ?? const [];
      for (final part in parts) {
        final data = part is Map ? (part['inlineData']?['data']) : null;
        if (data is String && data.isNotEmpty) {
          events.add(IncomingAudioEvent(base64Decode(data)));
        }
      }

      final output = content['outputTranscription']?['text'];
      if (output is String && output.isNotEmpty) {
        _turnText += output;
        events.add(_assistantTranscript(isFinal: false));
      }

      if (content['turnComplete'] == true) {
        if (_turnText.isNotEmpty) {
          events.add(_assistantTranscript(isFinal: true));
        }
        _turnText = '';
        _userText = '';
        _turnCount++;
      }
    }

    final error = message['error'];
    if (error is Map) {
      events.add(IncomingErrorEvent(
          error['message']?.toString() ?? 'Gemini error', error));
    }

    if (events.isEmpty && message.isNotEmpty) {
      events.add(IncomingCustomEvent(message.keys.first, message));
    }
    return events;
  }

  IncomingTranscriptEvent _assistantTranscript({required bool isFinal}) {
    return IncomingTranscriptEvent(VoiceAgentMessage(
      id: 'gemini_turn_$_turnCount',
      role: VoiceRole.assistant,
      text: _turnText,
      timestamp: DateTime.now(),
      isFinal: isFinal,
    ));
  }
}
