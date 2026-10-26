import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../agent/voice_agent_tool.dart';
import '../../core/voice_agent_client.dart';
import '../../core/voice_agent_config.dart';
import '../../core/voice_agent_message.dart';
import '../../core/voice_agent_state.dart';
import 'hugging_face_config.dart';

/// A specialized Voice Agent client that connects directly to open-source
/// models on Hugging Face with native Agentic Tool Calling capabilities.
class HuggingFaceVoiceClient extends VoiceAgentClient {
  /// The Hugging Face model and authentication configuration.
  final HuggingFaceConfig hfConfig;

  final http.Client _httpClient = http.Client();
  final List<Map<String, dynamic>> _conversationHistory = [];
  Timer? _speechSimulationTimer;
  bool _isCancelled = false;

  /// Creates a [HuggingFaceVoiceClient].
  HuggingFaceVoiceClient({
    required this.hfConfig,
    super.protocol,
  }) : super(
          config: VoiceAgentConfig(
            serverUrl:
                '${hfConfig.effectiveBaseUrl}/models/${hfConfig.llmModel}',
            token: hfConfig.apiKey,
            tools: hfConfig.tools,
          ),
        );

  @override
  Future<void> connect() async {
    _isCancelled = false;
    updateState(VoiceAgentState.connecting);

    try {
      final uri = Uri.parse('https://huggingface.co/api/whoami-v2');
      final response = await _httpClient.get(
        uri,
        headers: {'Authorization': 'Bearer ${hfConfig.apiKey}'},
      );

      if (response.statusCode == 401) {
        emitError('Hugging Face rejected the access token (401).');
        updateState(VoiceAgentState.error);
        return;
      }
      if (response.statusCode != 200) {
        dev.log('HuggingFace: API token returned status ${response.statusCode}',
            name: 'HuggingFaceVoice');
      }

      updateState(VoiceAgentState.idle);
      dev.log('HuggingFaceVoiceClient ready with model: ${hfConfig.llmModel}',
          name: 'HuggingFaceVoice');
    } catch (e) {
      dev.log('HuggingFace connection check: $e', name: 'HuggingFaceVoice');
      updateState(VoiceAgentState.idle);
    }
  }

  @override
  void sendText(String text) async {
    if (text.trim().isEmpty) return;

    _isCancelled = false;
    final now = DateTime.now();

    // 1. Emit user message
    final userMessage = VoiceAgentMessage(
      id: now.microsecondsSinceEpoch.toString(),
      role: VoiceRole.user,
      text: text,
      timestamp: now,
    );
    emitTranscript(userMessage);
    // A yes/no answer to a pending tool confirmation resumes the paused turn.
    if (resolveConfirmationFromText(text)) return;
    _conversationHistory.add({'role': 'user', 'content': text});

    updateState(VoiceAgentState.thinking);

    try {
      // 2. Call Hugging Face with agentic tool loop
      final assistantReply = await _processAgentTurn();
      if (_isCancelled) return;

      if (assistantReply.isNotEmpty) {
        final assistantMsg = VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: assistantReply,
          timestamp: DateTime.now(),
        );
        emitTranscript(assistantMsg);
        _conversationHistory
            .add({'role': 'assistant', 'content': assistantReply});

        // 3. Synthesize speech and play audio
        updateState(VoiceAgentState.speaking);
        await _synthesizeAndSpeak(assistantReply);
      } else {
        updateState(VoiceAgentState.idle);
      }
    } catch (e, stack) {
      dev.log('Hugging Face inference error: $e',
          name: 'HuggingFaceVoice', error: e, stackTrace: stack);
      emitError(e.toString());
      updateState(VoiceAgentState.error);
    }
  }

  @override
  void sendAudio(List<int> pcmBytes) async {
    if (pcmBytes.isEmpty || isMuted) return;

    updateState(VoiceAgentState.listening);

    try {
      final transcriptionUrl = Uri.parse(
        '${hfConfig.effectiveBaseUrl}/models/${hfConfig.sttModel}',
      );

      final response = await _httpClient.post(
        transcriptionUrl,
        headers: {
          'Authorization': 'Bearer ${hfConfig.apiKey}',
          'Content-Type': 'audio/wav',
        },
        body: _pcmToWav(pcmBytes),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final recognizedText = decoded['text']?.toString() ?? '';
        if (recognizedText.isNotEmpty) {
          sendText(recognizedText);
        } else {
          updateState(VoiceAgentState.idle);
        }
      } else {
        throw Exception(
            'Hugging Face STT failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      dev.log('Hugging Face STT error: $e', name: 'HuggingFaceVoice');
      emitError(e.toString());
      updateState(VoiceAgentState.error);
    }
  }

  @override
  void interrupt() {
    _isCancelled = true;
    _speechSimulationTimer?.cancel();
    super.interrupt();
  }

  /// Wraps raw PCM16 samples in a WAV header so Whisper can decode them.
  List<int> _pcmToWav(List<int> pcm) {
    final audio = config.audioConfig;
    final byteRate = audio.sampleRate * audio.channels * 2;
    final header = ByteData(44)
      ..setUint32(0, 0x52494646) // RIFF
      ..setUint32(4, 36 + pcm.length, Endian.little)
      ..setUint32(8, 0x57415645) // WAVE
      ..setUint32(12, 0x666d7420) // fmt
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little) // PCM
      ..setUint16(22, audio.channels, Endian.little)
      ..setUint32(24, audio.sampleRate, Endian.little)
      ..setUint32(28, byteRate, Endian.little)
      ..setUint16(32, audio.channels * 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461) // data
      ..setUint32(40, pcm.length, Endian.little);
    return [...header.buffer.asUint8List(), ...pcm];
  }

  /// Executes LLM call and recurses if model requests tool calls.
  Future<String> _processAgentTurn({int depth = 0}) async {
    if (depth > 5) {
      return 'Action execution loop exceeded maximum depth.';
    }

    final chatUrl = Uri.parse(hfConfig.chatCompletionsUrl);

    final messages = [
      {'role': 'system', 'content': hfConfig.systemPrompt},
      ..._conversationHistory,
    ];

    final requestPayload = <String, dynamic>{
      'model': hfConfig.llmModel,
      'messages': messages,
      'temperature': hfConfig.temperature,
      'max_tokens': hfConfig.maxTokens,
    };

    if (hfConfig.tools.isNotEmpty) {
      requestPayload['tools'] =
          hfConfig.tools.map((t) => t.toFunctionSchema()).toList();
    }

    final response = await _httpClient.post(
      chatUrl,
      headers: {
        'Authorization': 'Bearer ${hfConfig.apiKey}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(requestPayload),
    );

    if (response.statusCode != 200) {
      throw Exception(
          'Hugging Face LLM failed (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final choices = decoded['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      return 'No response from model.';
    }

    final message = choices[0]['message'] as Map<String, dynamic>;
    final toolCalls = message['tool_calls'] as List?;

    // If model requested tool calls, execute them and feedback to LLM
    if (toolCalls != null && toolCalls.isNotEmpty) {
      _conversationHistory.add(message);

      for (final rawCall in toolCalls) {
        final id = rawCall['id']?.toString() ??
            DateTime.now().microsecondsSinceEpoch.toString();
        final func = rawCall['function'] as Map<String, dynamic>? ?? {};
        final toolName = func['name']?.toString() ?? '';
        final rawArguments = func['arguments'];

        Map<String, dynamic> parsedArguments = {};
        if (rawArguments is String && rawArguments.isNotEmpty) {
          try {
            parsedArguments = jsonDecode(rawArguments);
          } catch (_) {}
        } else if (rawArguments is Map<String, dynamic>) {
          parsedArguments = rawArguments;
        }

        final call = VoiceAgentToolCall(
          id: id,
          name: toolName,
          arguments: parsedArguments,
        );

        // The model phrases the outcome itself, so the raw output is not spoken.
        final result = await handleToolCall(call, announce: false);
        if (_isCancelled) return '';
        _conversationHistory.add(result.toToolMessage());
      }

      // Re-invoke model with tool execution output
      return await _processAgentTurn(depth: depth + 1);
    }

    return message['content']?.toString().trim() ?? '';
  }

  Future<void> _synthesizeAndSpeak(String text) async {
    final ttsModel = hfConfig.ttsModel;
    if (ttsModel == null) {
      await speak(text);
      return;
    }

    try {
      final ttsUrl = Uri.parse(
        '${hfConfig.effectiveBaseUrl}/models/$ttsModel',
      );

      final ttsResponse = await _httpClient.post(
        ttsUrl,
        headers: {
          'Authorization': 'Bearer ${hfConfig.apiKey}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'inputs': text}),
      );

      if (ttsResponse.statusCode == 200) {
        emitIncomingAudio(ttsResponse.bodyBytes);
      }
    } catch (_) {
      // Fallback
    }

    final durationSeconds = math.max(2, (text.split(' ').length / 3).round());
    final completer = Completer<void>();
    int ticks = 0;
    final maxTicks = durationSeconds * 10;

    _speechSimulationTimer?.cancel();
    _speechSimulationTimer =
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_isCancelled || ticks >= maxTicks) {
        timer.cancel();
        updateAudioLevel(0.0);
        if (!completer.isCompleted) completer.complete();
        return;
      }
      ticks++;
      final wave = 0.3 + (0.7 * math.Random().nextDouble());
      updateAudioLevel(wave);
    });

    await completer.future;
    if (!_isCancelled) {
      updateState(VoiceAgentState.idle);
    }
  }

  @override
  Future<void> disconnect() async {
    _isCancelled = true;
    _speechSimulationTimer?.cancel();
    updateState(VoiceAgentState.disconnected);
  }

  @override
  void dispose() {
    _isCancelled = true;
    _speechSimulationTimer?.cancel();
    _httpClient.close();
    super.dispose();
  }
}
