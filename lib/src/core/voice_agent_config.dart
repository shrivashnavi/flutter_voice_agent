import 'package:flutter/foundation.dart';
import '../agent/voice_agent_tool.dart';
import '../protocol/default_json_protocol.dart';
import '../protocol/elevenlabs_protocol.dart';
import '../protocol/gemini_live_protocol.dart';
import '../protocol/openai_realtime_protocol.dart';
import '../protocol/voice_agent_protocol.dart';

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

  /// Wire protocol for the backend. Presets set this for you; when null the
  /// client uses its own protocol (the [DefaultJsonProtocol] by default).
  final VoiceAgentProtocol? protocol;

  /// Whether final assistant replies are read aloud with the device voice.
  /// Set to false if you play the provider's audio from
  /// `VoiceAgentClient.incomingAudioStream` yourself.
  final bool speakAssistantReplies;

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
    this.protocol,
    this.speakAssistantReplies = true,
  });

  /// Whether a remote backend server URL was supplied.
  bool get isRemote => serverUrl.trim().isNotEmpty;

  /// Preset for the OpenAI Realtime API.
  ///
  /// On native platforms the API key is sent as a handshake header. Browsers
  /// cannot send headers, so on Flutter Web connect through your own backend.
  factory VoiceAgentConfig.openAI({
    required String apiKey,
    String model = 'gpt-realtime-2.1',
    String? instructions,
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentConfig(
      serverUrl: 'wss://api.openai.com/v1/realtime?model=$model',
      headers: {'Authorization': 'Bearer $apiKey'},
      protocol: OpenAIRealtimeProtocol(instructions: instructions),
      tools: tools,
      pingInterval: null,
      metadata: {'provider': 'openai', 'model': model, ...?metadata},
    );
  }

  /// Preset for the Google Gemini Live API.
  factory VoiceAgentConfig.gemini({
    required String apiKey,
    String model = 'gemini-3.8-live',
    String? instructions,
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? metadata,
  }) {
    return VoiceAgentConfig(
      serverUrl:
          'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent',
      queryParameters: {'key': apiKey},
      protocol: GeminiLiveProtocol(model: model, instructions: instructions),
      tools: tools,
      pingInterval: null,
      metadata: {'provider': 'gemini', 'model': model, ...?metadata},
    );
  }

  /// Preset for an ElevenLabs Agent.
  ///
  /// Public agents only need [agentId]. For private agents, fetch a signed
  /// URL on your backend and pass it as [signedUrl] so the API key never
  /// ships inside the app.
  factory VoiceAgentConfig.elevenLabs({
    String? agentId,
    String? signedUrl,
    List<VoiceAgentTool> tools = const [],
    Map<String, dynamic>? dynamicVariables,
    Map<String, dynamic>? metadata,
  }) {
    assert(agentId != null || signedUrl != null,
        'Provide an agentId or a signedUrl.');
    return VoiceAgentConfig(
      serverUrl: signedUrl ??
          'wss://api.elevenlabs.io/v1/convai/conversation?agent_id=$agentId',
      protocol: ElevenLabsProtocol(dynamicVariables: dynamicVariables),
      tools: tools,
      pingInterval: null,
      metadata: {
        'provider': 'elevenlabs',
        if (agentId != null) 'agent_id': agentId,
        ...?metadata
      },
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
