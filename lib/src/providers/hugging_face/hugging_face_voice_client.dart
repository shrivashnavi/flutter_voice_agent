import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math' as math;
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
      }

      if (!_isCancelled) {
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
        body: pcmBytes,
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
    updateAudioLevel(0.0);
    updateState(VoiceAgentState.interrupted);

    Future.delayed(const Duration(milliseconds: 300), () {
      if (state == VoiceAgentState.interrupted) {
        updateState(VoiceAgentState.idle);
      }
    });
  }

  /// Executes LLM call and recurses if model requests tool calls.
  Future<String> _processAgentTurn({int depth = 0}) async {
    if (depth > 5) {
      return 'Action execution loop exceeded maximum depth.';
    }

    final chatUrl = Uri.parse(
      '${hfConfig.effectiveBaseUrl}/models/${hfConfig.llmModel}/v1/chat/completions',
    );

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

        final result = await executeTool(call);
        _conversationHistory.add(result.toToolMessage());
      }

      // Re-invoke model with tool execution output
      return await _processAgentTurn(depth: depth + 1);
    }

    return message['content']?.toString().trim() ?? '';
  }

  Future<void> _synthesizeAndSpeak(String text) async {
    try {
      final ttsUrl = Uri.parse(
        '${hfConfig.effectiveBaseUrl}/models/${hfConfig.ttsModel}',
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
