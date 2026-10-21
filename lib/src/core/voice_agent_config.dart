import 'package:flutter/foundation.dart';
import '../agent/voice_agent_tool.dart';

/// Audio streaming configuration parameters.
@immutable
class AudioFormatConfig {
  /// The audio sample rate in Hz (e.g. 16000, 24000, 48000). Default is 16000.
  final int sampleRate;

  /// The number of audio channels (1 = mono, 2 = stereo). Default is 1.
  final int channels;

  /// Audio format/encoding identifier (e.g. 'pcm16', 'opus'). Default is 'pcm16'.
  final String format;

  /// Creates an [AudioFormatConfig].
  const AudioFormatConfig({
    this.sampleRate = 16000,
    this.channels = 1,
    this.format = 'pcm16',
  });

  /// Serializes audio config to a map for network handshakes.
  Map<String, dynamic> toMap() {
    return {
      'sample_rate': sampleRate,
      'channels': channels,
      'format': format,
    };
  }
}

/// Universal configuration for establishing a connection to any real-time Voice Agent backend.
///
/// If [serverUrl] is empty or omitted, the agent operates in standalone conversational mode.
@immutable
class VoiceAgentConfig {
  /// The WebSocket or Realtime streaming endpoint URL.
  /// If empty, operates as an out-of-the-box local voice agent.
  final String serverUrl;

  /// Static authentication token, API key, or JWT.
  final String? token;

  /// Dynamic asynchronous token provider callback.
  final Future<String> Function()? tokenProvider;

  /// Optional HTTP headers passed during the initial connection handshake.
  final Map<String, String>? headers;

  /// Query parameters to be dynamically appended to [serverUrl].
  final Map<String, dynamic>? queryParameters;

  /// Arbitrary domain metadata (e.g. userId, sessionId, room, conversationContext).
  final Map<String, dynamic>? metadata;

  /// Custom JSON payload sent immediately when the connection is established.
  final Map<String, dynamic>? initialPayload;

  /// Action tools and function capabilities registered with this voice agent.
  final List<VoiceAgentTool> tools;

  /// Audio encoding and sampling specifications.
  final AudioFormatConfig audioConfig;

  /// When true, speaking by the user immediately triggers an interruption (barge-in) event.
  final bool enableBargeIn;

  /// Periodic ping interval to keep the WebSocket connection alive. Defaults to 15 seconds.
  final Duration? pingInterval;

  /// Maximum reconnect attempts upon connection drops. Defaults to 3.
  final int maxReconnectAttempts;

  /// Delay between reconnection attempts. Defaults to 2 seconds.
  final Duration reconnectDelay;

  /// Creates a new [VoiceAgentConfig].
  const VoiceAgentConfig({
    this.serverUrl = '',
    this.token,
    this.tokenProvider,
    this.headers,
    this.queryParameters,
    this.metadata,
    this.initialPayload,
    this.tools = const [],
    this.audioConfig = const AudioFormatConfig(),
    this.enableBargeIn = true,
    this.pingInterval = const Duration(seconds: 15),
    this.maxReconnectAttempts = 3,
    this.reconnectDelay = const Duration(seconds: 2),
  });

  /// Whether a remote backend server URL was supplied.
  bool get isRemote => serverUrl.trim().isNotEmpty;

  /// Preset for OpenAI Realtime Voice API (GPT-4o Realtime Voice).
  factory VoiceAgentConfig.openAI({
    required String apiKey,
    String model = 'gpt-4o-realtime-preview',
    String voice = 'alloy',
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentConfig(
      serverUrl: 'wss://api.openai.com/v1/realtime?model=$model',
      token: apiKey,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'OpenAI-Beta': 'realtime=v1',
      },
      tools: tools,
      initialPayload: {
        'type': 'session.update',
        'session': {
          'modalities': ['text', 'audio'],
          'voice': voice,
          if (tools.isNotEmpty)
            'tools': tools.map((t) => t.toFunctionSchema()).toList(),
        },
      },
      metadata: {'provider': 'openai', ...?metadata},
    );
  }

  /// Preset for Google Gemini Multimodal Live API.
  factory VoiceAgentConfig.gemini({
    required String apiKey,
    String model = 'gemini-2.0-flash-exp',
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentConfig(
      serverUrl:
          'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent?key=$apiKey',
      token: apiKey,
      tools: tools,
      metadata: {'provider': 'gemini', 'model': model, ...?metadata},
    );
  }

  /// Preset for ElevenLabs Conversational AI Agent.
  factory VoiceAgentConfig.elevenLabs({
    required String agentId,
    String? apiKey,
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentConfig(
      serverUrl:
          'wss://api.elevenlabs.io/v1/convai/conversation?agent_id=$agentId',
      token: apiKey,
      headers: apiKey != null ? {'xi-api-key': apiKey} : null,
      tools: tools,
      metadata: {'provider': 'elevenlabs', 'agent_id': agentId, ...?metadata},
    );
  }

  /// Preset for connecting to a real-time Hugging Face Space running WebSockets.
  factory VoiceAgentConfig.huggingFaceSpace({
    required String spaceName,
    String? hfToken,
    String wsPath = '/ws',
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    String host;
    if (spaceName.startsWith('http://') || spaceName.startsWith('https://')) {
      final uri = Uri.parse(spaceName);
      host = uri.host;
    } else {
      final normalized =
          spaceName.replaceAll('/', '-').replaceAll('_', '-').toLowerCase();
      host = '$normalized.hf.space';
    }

    final path = wsPath.startsWith('/') ? wsPath : '/$wsPath';
    final serverUrl = 'wss://$host$path';

    return VoiceAgentConfig(
      serverUrl: serverUrl,
      token: hfToken,
      headers: hfToken != null ? {'Authorization': 'Bearer $hfToken'} : null,
      tools: tools,
      metadata: {
        'provider': 'hugging_face_space',
        'space': spaceName,
        ...?metadata,
      },
    );
  }

  /// Asynchronously resolves the full URI including resolved query parameters and token.
  Future<Uri> resolveUri() async {
    final baseUri = Uri.parse(serverUrl);
    final params = Map<String, dynamic>.from(baseUri.queryParameters);

    if (queryParameters != null) {
      params.addAll(queryParameters!);
    }

    if (token != null && !params.containsKey('token')) {
      params['token'] = token!;
    } else if (tokenProvider != null && !params.containsKey('token')) {
      final fetchedToken = await tokenProvider!();
      if (fetchedToken.isNotEmpty) {
        params['token'] = fetchedToken;
      }
    }

    return baseUri.replace(queryParameters: params.isEmpty ? null : params);
  }

  /// Resolves the effective HTTP headers, appending Bearer auth if applicable.
  Future<Map<String, String>> resolveHeaders() async {
    final resolved = Map<String, String>.from(headers ?? {});

    if (!resolved.containsKey('Authorization')) {
      if (token != null && token!.isNotEmpty) {
        resolved['Authorization'] = 'Bearer $token';
      } else if (tokenProvider != null) {
        final fetchedToken = await tokenProvider!();
        if (fetchedToken.isNotEmpty) {
          resolved['Authorization'] = 'Bearer $fetchedToken';
        }
      }
    }

    return resolved;
  }
}
