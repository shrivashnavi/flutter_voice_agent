import 'package:flutter/foundation.dart';
import '../../agent/voice_agent_tool.dart';

/// Configuration for integrating any open-source AI model hosted on Hugging Face.
@immutable
class HuggingFaceConfig {
  /// Your Hugging Face user access token (e.g. `hf_...`).
  final String apiKey;

  /// The LLM model repository on Hugging Face for conversation intelligence.
  /// Pick a model that supports tool calling on the Inference Providers
  /// router. Examples:
  /// - `meta-llama/Llama-3.1-8B-Instruct`
  /// - `mistralai/Mistral-7B-Instruct-v0.3`
  /// - `deepseek-ai/DeepSeek-R1-Distill-Qwen-8B`
  /// - `google/gemma-2-9b-it`
  final String llmModel;

  /// Speech-to-Text model on Hugging Face. Defaults to `openai/whisper-large-v3-turbo`.
  final String sttModel;

  /// Optional Text-to-Speech model on Hugging Face (e.g. `facebook/mms-tts-eng`).
  ///
  /// When null (the default) replies are spoken with the device voice. When
  /// set, synthesized audio is delivered on `incomingAudioStream` for your
  /// app to play.
  final String? ttsModel;

  /// Optional dedicated Hugging Face Inference Endpoint URL. When set, it is
  /// used for chat (`/v1/chat/completions`), STT and TTS requests.
  final String? customEndpointUrl;

  /// Optional system instruction persona for the conversational model.
  final String systemPrompt;

  /// Action tools and device functions registered with the model.
  final List<VoiceAgentTool> tools;

  /// Sampling temperature for the model (0.0 to 2.0). Defaults to 0.7.
  final double temperature;

  /// Maximum tokens generated per voice turn. Defaults to 256.
  final int maxTokens;

  /// Creates a [HuggingFaceConfig].
  const HuggingFaceConfig({
    required this.apiKey,
    this.llmModel = 'meta-llama/Llama-3.1-8B-Instruct',
    this.sttModel = 'openai/whisper-large-v3-turbo',
    this.ttsModel,
    this.customEndpointUrl,
    this.systemPrompt =
        'You are a helpful, proactive AI voice agent capable of executing actions like taking notes, managing calendars, making calls, and checking orders.',
    this.tools = const [],
    this.temperature = 0.7,
    this.maxTokens = 256,
  });

  /// Base URL for the speech models (HF Inference provider or custom endpoint).
  String get effectiveBaseUrl =>
      customEndpointUrl ?? 'https://router.huggingface.co/hf-inference';

  /// OpenAI-compatible chat completions URL used for the conversation model.
  String get chatCompletionsUrl => customEndpointUrl != null
      ? '$customEndpointUrl/v1/chat/completions'
      : 'https://router.huggingface.co/v1/chat/completions';
}
