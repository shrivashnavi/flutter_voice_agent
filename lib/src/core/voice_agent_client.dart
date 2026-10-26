import 'dart:async';
import 'dart:developer' as dev;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../agent/voice_agent_intent_engine.dart';
import '../agent/voice_agent_tool.dart';
import '../protocol/default_json_protocol.dart';
import '../protocol/voice_agent_protocol.dart';
import 'voice_agent_config.dart';
import 'voice_agent_message.dart';
import 'voice_agent_state.dart';
import 'ws_connector.dart';

/// The reactive client for real-time Voice Agent conversations.
///
/// Features native microphone speech recognition (STT) and voice speech synthesis (TTS)
/// so the agent genuinely listens to the user's real queries and speaks back out loud.
class VoiceAgentClient extends ChangeNotifier {
  /// The active connection configuration.
  final VoiceAgentConfig config;

  /// The protocol adapter used to encode and decode WebSocket messages.
  ///
  /// Resolved from the constructor argument, then [VoiceAgentConfig.protocol],
  /// then [DefaultJsonProtocol].
  final VoiceAgentProtocol protocol;

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _speech = SpeechToText();
  final Map<String, VoiceAgentTool> _tools = {};
  VoiceAgentToolCall? _pendingConfirmation;
  Completer<bool>? _confirmationCompleter;

  bool _speechInitialized = false;
  String _lastRecognizedWords = '';

  WebSocketChannel? _channel;
  StreamSubscription? _channelSubscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  Timer? _wavePulseTimer;
  int _reconnectAttempts = 0;
  bool _isManuallyClosed = false;
  bool _isMuted = false;
  bool _isDisposed = false;

  VoiceAgentState _state = VoiceAgentState.disconnected;
  double _currentAudioLevel = 0.0;

  // Stream controllers
  final _stateController = StreamController<VoiceAgentState>.broadcast();
  final _transcriptController = StreamController<VoiceAgentMessage>.broadcast();
  final _audioLevelController = StreamController<double>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _incomingAudioController = StreamController<List<int>>.broadcast();
  final _toolCallController = StreamController<VoiceAgentToolCall>.broadcast();
  final _toolResultController =
      StreamController<VoiceAgentToolResult>.broadcast();

  /// Creates a [VoiceAgentClient] instance.
  VoiceAgentClient({
    VoiceAgentConfig? config,
    VoiceAgentProtocol? protocol,
  })  : config = config ?? const VoiceAgentConfig(),
        protocol = protocol ?? config?.protocol ?? const DefaultJsonProtocol() {
    registerTools(this.config.tools);
    _initTts();
  }

  void _initTts() {
    _tts.setStartHandler(() {
      updateState(VoiceAgentState.speaking);
      _startVoicePulseAnimation();
    });

    _tts.setCompletionHandler(() {
      _stopVoicePulseAnimation();
      updateState(VoiceAgentState.idle);
    });

    _tts.setCancelHandler(() {
      _stopVoicePulseAnimation();
      updateState(VoiceAgentState.idle);
    });

    _tts.setErrorHandler((msg) {
      _stopVoicePulseAnimation();
      dev.log('TTS Error: $msg', name: 'VoiceAgent');
      updateState(VoiceAgentState.idle);
    });
  }

  Future<bool> _initSpeech() async {
    if (_speechInitialized) return true;
    try {
      _speechInitialized = await _speech.initialize(
        onStatus: (status) {
          dev.log('Speech status: $status', name: 'VoiceAgent');
          if (status == 'notListening' || status == 'done') {
            if (_state == VoiceAgentState.listening) {
              _onUserSpeechFinished();
            }
          }
        },
        onError: (errorNotification) {
          dev.log('Speech error: ${errorNotification.errorMsg}',
              name: 'VoiceAgent');
          if (_state == VoiceAgentState.listening) {
            updateState(VoiceAgentState.idle);
          }
        },
      );
    } catch (e) {
      dev.log('SpeechToText init exception: $e', name: 'VoiceAgent');
      _speechInitialized = false;
    }
    return _speechInitialized;
  }

  /// Current reactive state of the voice agent.
  VoiceAgentState get state => _state;

  /// Whether the local microphone is currently muted.
  bool get isMuted => _isMuted;

  /// Current audio volume level (0.0 to 1.0).
  double get currentAudioLevel => _currentAudioLevel;

  /// Active tool call waiting for user confirmation.
  VoiceAgentToolCall? get pendingConfirmation => _pendingConfirmation;

  /// Stream of state transitions.
  Stream<VoiceAgentState> get stateStream => _stateController.stream;

  /// Stream of incoming transcribed user or assistant messages.
  Stream<VoiceAgentMessage> get transcriptStream =>
      _transcriptController.stream;

  /// Stream of real-time audio energy levels (0.0 to 1.0) for visualizers.
  Stream<double> get audioLevelStream => _audioLevelController.stream;

  /// Stream of error messages.
  Stream<String> get errorStream => _errorController.stream;

  /// Stream of incoming synthesized audio chunks.
  Stream<List<int>> get incomingAudioStream => _incomingAudioController.stream;

  /// Stream of tool execution requests from the AI agent.
  Stream<VoiceAgentToolCall> get toolCallStream => _toolCallController.stream;

  /// Stream of tool execution results.
  Stream<VoiceAgentToolResult> get toolResultStream =>
      _toolResultController.stream;

  /// Registers an action capability tool that the agent can execute.
  void registerTool(VoiceAgentTool tool) {
    _tools[tool.name] = tool;
  }

  /// Registers multiple tools at once.
  void registerTools(List<VoiceAgentTool> tools) {
    for (final t in tools) {
      registerTool(t);
    }
  }

  /// Connects to the backend if configured, or initializes standalone voice mode.
  Future<void> connect() async {
    if (_state == VoiceAgentState.connecting || _state.isConnected) {
      return;
    }

    _isManuallyClosed = false;

    // 1. Standalone Mode: If no server URL is given, act as voice agent directly
    if (!config.isRemote) {
      updateState(VoiceAgentState.idle);
      await _initSpeech();
      dev.log('VoiceAgentClient: Initialized in standalone voice agent mode',
          name: 'VoiceAgent');
      return;
    }

    // 2. Remote Backend Mode: Connect via WebSocket
    updateState(VoiceAgentState.connecting);

    try {
      final uri = await config.resolveUri();
      final headers = await config.resolveHeaders();

      // Query parameters can hold API keys, so they are left out of the log.
      dev.log(
          'VoiceAgentClient: Connecting to '
          '${uri.scheme}://${uri.authority}${uri.path}',
          name: 'VoiceAgent');

      _channel = connectWebSocket(uri, headers);

      await _channel?.ready;

      _reconnectAttempts = 0;
      updateState(VoiceAgentState.idle);
      await _initSpeech();

      _send(protocol.formatHandshake(config));

      _startPingTimer();
      _listenToChannel();
    } catch (e, stack) {
      dev.log('VoiceAgentClient connection error: $e',
          name: 'VoiceAgent', error: e, stackTrace: stack);
      updateState(VoiceAgentState.error);
      emitError(e.toString());
      _scheduleReconnect();
    }
  }

  void _listenToChannel() {
    _channelSubscription?.cancel();
    _channelSubscription = _channel?.stream.listen(
      (message) async {
        for (final event in protocol.parseIncomingAll(message)) {
          await _handleIncomingEvent(event);
        }
      },
      onError: (error) {
        dev.log('VoiceAgentClient stream error: $error', name: 'VoiceAgent');
        updateState(VoiceAgentState.error);
        emitError(error.toString());
        _scheduleReconnect();
      },
      onDone: () {
        dev.log('VoiceAgentClient stream closed by server', name: 'VoiceAgent');
        if (!_isManuallyClosed) {
          _scheduleReconnect();
        } else {
          updateState(VoiceAgentState.disconnected);
        }
      },
      cancelOnError: true,
    );
  }

  Future<void> _handleIncomingEvent(VoiceAgentIncomingEvent event) async {
    if (event is IncomingTranscriptEvent) {
      final message = event.message;
      emitTranscript(message);
      if (message.isAssistant && message.isFinal && message.text.isNotEmpty) {
        if (config.speakAssistantReplies) {
          await speak(message.text);
        } else if (_state == VoiceAgentState.thinking) {
          updateState(VoiceAgentState.idle);
        }
      }
    } else if (event is IncomingStateEvent) {
      updateState(event.state);
    } else if (event is IncomingAudioEvent) {
      emitIncomingAudio(event.audioBytes);
      if (_state != VoiceAgentState.speaking) {
        updateState(VoiceAgentState.speaking);
      }
    } else if (event is IncomingToolCallEvent) {
      await handleToolCall(event.toolCall);
    } else if (event is IncomingInterruptedEvent) {
      if (_state == VoiceAgentState.speaking) {
        await _tts.stop();
        _stopVoicePulseAnimation();
        updateState(VoiceAgentState.idle);
      }
    } else if (event is IncomingPingEvent) {
      _send(event.reply);
    } else if (event is IncomingErrorEvent) {
      emitError(event.message);
    }
  }

  /// Sends one frame, or each frame of a list, over the open connection.
  void _send(dynamic frame) {
    if (frame == null || _channel == null) return;
    if (frame is List && frame is! List<int>) {
      for (final f in frame) {
        _send(f);
      }
      return;
    }
    _channel?.sink.add(frame);
  }

  /// Toggles live microphone speech recognition or cuts off active speaking.
  void toggleListening() {
    if (_state == VoiceAgentState.speaking) {
      interrupt();
    } else if (_state == VoiceAgentState.listening) {
      stopListening();
    } else {
      startListening();
    }
  }

  /// Activates the real phone microphone to capture and transcribe user queries.
  Future<void> startListening() async {
    if (_isMuted) return;

    // Halt any active speech output
    await _tts.stop();
    _stopVoicePulseAnimation();
    _lastRecognizedWords = '';

    final available = await _initSpeech();
    if (!available) {
      dev.log('Speech recognition not available on this device',
          name: 'VoiceAgent');
      // Fallback: prompt for user input
      updateState(VoiceAgentState.idle);
      return;
    }

    updateState(VoiceAgentState.listening);

    try {
      await _speech.listen(
        onResult: (result) {
          _lastRecognizedWords = result.recognizedWords;

          // Real-time streaming subtitles of user speech
          emitTranscript(
            VoiceAgentMessage(
              id: 'user_live_query',
              role: VoiceRole.user,
              text: _lastRecognizedWords,
              timestamp: DateTime.now(),
              isFinal: result.finalResult,
            ),
          );

          updateAudioLevel(0.4 + (0.6 * math.Random().nextDouble()));

          if (result.finalResult) {
            _onUserSpeechFinished();
          }
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 2),
          cancelOnError: true,
          partialResults: true,
        ),
      );
    } catch (e) {
      dev.log('Speech listen error: $e', name: 'VoiceAgent');
      updateState(VoiceAgentState.idle);
    }
  }

  /// Stops capturing microphone input and processes what was heard.
  Future<void> stopListening() async {
    try {
      await _speech.stop();
    } catch (_) {}
    _onUserSpeechFinished();
  }

  void _onUserSpeechFinished() {
    if (_state != VoiceAgentState.listening) return;

    final query = _lastRecognizedWords.trim();
    if (query.isEmpty) {
      updateState(VoiceAgentState.idle);
      return;
    }

    // Process the recognized query
    sendText(query);
  }

  /// Synthesizes speech out loud through the device speaker.
  Future<void> speak(String text) async {
    if (text.trim().isEmpty || _isMuted) return;

    try {
      await _tts.stop();
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(0.5);
      await _tts.speak(text);
    } catch (e) {
      dev.log('VoiceAgent TTS error: $e', name: 'VoiceAgent');
      _startVoicePulseAnimation();
      Future.delayed(Duration(milliseconds: math.max(1500, text.length * 70)),
          () {
        _stopVoicePulseAnimation();
        updateState(VoiceAgentState.idle);
      });
    }
  }

  void _startVoicePulseAnimation() {
    _wavePulseTimer?.cancel();
    _wavePulseTimer = Timer.periodic(const Duration(milliseconds: 80), (t) {
      if (_state != VoiceAgentState.speaking) {
        t.cancel();
        updateAudioLevel(0.0);
        return;
      }
      final wave = 0.35 + (0.65 * math.Random().nextDouble());
      updateAudioLevel(wave);
    });
  }

  void _stopVoicePulseAnimation() {
    _wavePulseTimer?.cancel();
    updateAudioLevel(0.0);
  }

  /// Runs a tool call requested by the agent and reports the result back.
  ///
  /// Tools with [VoiceAgentTool.requiresConfirmation] wait for the user to
  /// approve through [confirmTool] or by saying yes or no. When [announce]
  /// is true the result is read aloud; by default it is, unless a remote
  /// model will speak its own follow-up reply.
  Future<VoiceAgentToolResult> handleToolCall(
    VoiceAgentToolCall call, {
    bool? announce,
  }) async {
    final speakResult =
        announce ?? !(config.isRemote && protocol.modelRespondsToToolResults);
    if (!_toolCallController.isClosed) {
      _toolCallController.add(call);
    }
    final tool = _tools[call.name];
    final readableName = call.name.replaceAll('_', ' ');

    if (tool == null) {
      return _finishToolCall(
        VoiceAgentToolResult(
          toolCallId: call.id,
          name: call.name,
          isSuccess: false,
          error: 'Tool "${call.name}" is not registered on this client.',
        ),
        announcement:
            speakResult ? 'Tool "$readableName" is not available.' : null,
      );
    }

    if (tool.requiresConfirmation && !call.isConfirmed) {
      final confirmed = await _requestConfirmation(
        call,
        tool.confirmationMessage ?? 'Should I proceed with $readableName?',
      );
      if (!confirmed) {
        return _finishToolCall(
          VoiceAgentToolResult(
            toolCallId: call.id,
            name: call.name,
            isSuccess: false,
            error: 'User declined to authorize action "${call.name}".',
          ),
          announcement: speakResult ? 'Cancelled $readableName.' : null,
        );
      }
    }

    return executeTool(call.copyWith(isConfirmed: true), announce: speakResult);
  }

  Future<bool> _requestConfirmation(
      VoiceAgentToolCall call, String prompt) async {
    _confirmationCompleter?.complete(false);
    final completer = Completer<bool>();
    _confirmationCompleter = completer;
    _pendingConfirmation = call;
    if (!_isDisposed) {
      notifyListeners();
    }
    await _reply(prompt);
    return completer.future;
  }

  /// Approves or declines the tool call waiting in [pendingConfirmation].
  Future<void> confirmTool(VoiceAgentToolCall call, bool isConfirmed) async {
    if (_pendingConfirmation?.id != call.id) return;
    final completer = _confirmationCompleter;
    _pendingConfirmation = null;
    _confirmationCompleter = null;
    if (!_isDisposed) {
      notifyListeners();
    }
    completer?.complete(isConfirmed);
  }

  /// Resolves a pending confirmation from a spoken or typed yes/no answer.
  /// Returns true when [text] was consumed as the answer.
  @protected
  bool resolveConfirmationFromText(String text) {
    final pending = _pendingConfirmation;
    if (pending == null) return false;
    final intent = VoiceAgentIntentEngine.resolveIntent(
      userQuery: text,
      availableTools: const {},
      pendingConfirmation: pending,
    );
    if (!intent.isConfirmation) return false;
    confirmTool(pending, intent.confirmationValue ?? false);
    return true;
  }

  Future<VoiceAgentToolResult> _finishToolCall(
    VoiceAgentToolResult result, {
    String? announcement,
  }) async {
    _sendToolResult(result);
    if (announcement != null) {
      await _reply(announcement);
    } else {
      updateState(VoiceAgentState.thinking);
    }
    return result;
  }

  /// Shows [text] as an assistant message and speaks it.
  Future<void> _reply(String text) async {
    emitTranscript(
      VoiceAgentMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        role: VoiceRole.assistant,
        text: text,
        timestamp: DateTime.now(),
      ),
    );
    updateState(VoiceAgentState.speaking);
    await speak(text);
  }

  /// Executes a registered tool without asking for confirmation and reports
  /// its result back to the server. Prefer [handleToolCall], which respects
  /// [VoiceAgentTool.requiresConfirmation].
  Future<VoiceAgentToolResult> executeTool(
    VoiceAgentToolCall call, {
    bool announce = true,
  }) async {
    final tool = _tools[call.name];
    if (tool == null) {
      return VoiceAgentToolResult(
        toolCallId: call.id,
        name: call.name,
        isSuccess: false,
        error: 'Tool "${call.name}" not found.',
      );
    }

    dev.log('Executing action tool: ${call.name}', name: 'VoiceAgent');

    try {
      final output = await tool.handler(call.arguments);
      return await _finishToolCall(
        VoiceAgentToolResult(
          toolCallId: call.id,
          name: call.name,
          result: output,
          isSuccess: true,
        ),
        announcement: announce ? output.toString() : null,
      );
    } catch (e, stack) {
      dev.log('Error executing tool ${call.name}: $e',
          name: 'VoiceAgent', error: e, stackTrace: stack);
      return _finishToolCall(
        VoiceAgentToolResult(
          toolCallId: call.id,
          name: call.name,
          isSuccess: false,
          error: e.toString(),
        ),
        announcement: announce
            ? 'Failed to execute ${call.name.replaceAll('_', ' ')}: $e'
            : null,
      );
    }
  }

  void _sendToolResult(VoiceAgentToolResult result) {
    if (!_toolResultController.isClosed) {
      _toolResultController.add(result);
    }
    if (config.isRemote) {
      _send(protocol.formatToolResult(result));
    }
  }

  /// Sends raw audio bytes (PCM) recorded from local microphone.
  void sendAudio(List<int> pcmBytes) {
    if (_isMuted) return;

    if (_state != VoiceAgentState.listening) {
      updateState(VoiceAgentState.listening);
    }

    if (config.isRemote && _channel != null && _state.isConnected) {
      _send(protocol.formatAudioChunk(pcmBytes));
    }
  }

  /// Manually triggers an interruption (barge-in) to cut off agent speaking.
  void interrupt() {
    _tts.stop();
    try {
      _speech.stop();
    } catch (_) {}
    _stopVoicePulseAnimation();
    updateAudioLevel(0.0);
    updateState(VoiceAgentState.interrupted);

    if (config.isRemote && _channel != null && _state.isConnected) {
      _send(protocol.formatInterrupt());
    }

    Future.delayed(const Duration(milliseconds: 300), () {
      if (_state == VoiceAgentState.interrupted) {
        updateState(VoiceAgentState.idle);
      }
    });
  }

  /// Sends a text message or user prompt to the agent.
  void sendText(String text) {
    if (text.trim().isEmpty) return;

    emitTranscript(
      VoiceAgentMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        role: VoiceRole.user,
        text: text,
        timestamp: DateTime.now(),
      ),
    );
    if (resolveConfirmationFromText(text)) return;
    updateState(VoiceAgentState.thinking);

    if (!config.isRemote) {
      _processStandaloneQuery(text);
    } else if (_channel != null && _state.isConnected) {
      _send(protocol.formatTextMessage(text));
    } else {
      emitError('Not connected to the voice agent backend.');
      updateState(VoiceAgentState.idle);
    }
  }

  Future<void> _processStandaloneQuery(String userQuery) async {
    final intent = VoiceAgentIntentEngine.resolveIntent(
      userQuery: userQuery,
      availableTools: _tools,
    );

    // If user command resolved to an action tool
    if (intent.hasToolCall) {
      await handleToolCall(intent.toolCall!);
      return;
    }

    // Direct conversational, math, clock, or capabilities reply
    await _reply(intent.directReply ??
        'I processed "$userQuery". How else can I assist?');
  }

  /// Updates the normalized audio decibel level (0.0 to 1.0) for visualizer widgets.
  void updateAudioLevel(double level) {
    _currentAudioLevel = level.clamp(0.0, 1.0);
    if (!_audioLevelController.isClosed) {
      _audioLevelController.add(_currentAudioLevel);
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Toggles or updates the microphone mute state.
  void setMuted(bool muted) {
    _isMuted = muted;
    if (muted) {
      _tts.stop();
      try {
        _speech.stop();
      } catch (_) {}
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Updates the current reactive agent state.
  @protected
  void updateState(VoiceAgentState newState) {
    if (_isDisposed || _state == newState) return;
    _state = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Emits an incoming message to the transcript stream.
  @protected
  void emitTranscript(VoiceAgentMessage message) {
    if (!_transcriptController.isClosed) {
      _transcriptController.add(message);
    }
  }

  /// Emits an error event to the error stream.
  @protected
  void emitError(String error) {
    if (!_errorController.isClosed) {
      _errorController.add(error);
    }
  }

  /// Emits audio bytes to the incoming audio stream.
  @protected
  void emitIncomingAudio(List<int> bytes) {
    if (!_incomingAudioController.isClosed) {
      _incomingAudioController.add(bytes);
    }
  }

  /// Disconnects from the Voice Agent backend and cleans up connections.
  Future<void> disconnect() async {
    _isManuallyClosed = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _wavePulseTimer?.cancel();
    _tts.stop();
    try {
      await _speech.stop();
    } catch (_) {}
    await _channelSubscription?.cancel();
    await _channel?.sink.close();
    _channel = null;
    updateState(VoiceAgentState.disconnected);
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    if (config.pingInterval == null) return;

    _pingTimer = Timer.periodic(config.pingInterval!, (_) {
      if (_state.isConnected) {
        _send(protocol.formatPing());
      }
    });
  }

  void _scheduleReconnect() {
    _pingTimer?.cancel();
    if (_isManuallyClosed) return;

    if (_reconnectAttempts < config.maxReconnectAttempts) {
      _reconnectAttempts++;
      updateState(VoiceAgentState.connecting);
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(config.reconnectDelay, () {
        connect();
      });
    } else {
      updateState(VoiceAgentState.disconnected);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _isManuallyClosed = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _wavePulseTimer?.cancel();
    _tts.stop();
    try {
      _speech.stop();
    } catch (_) {}
    _channelSubscription?.cancel();
    _channel?.sink.close();
    _channel = null;

    _stateController.close();
    _transcriptController.close();
    _audioLevelController.close();
    _errorController.close();
    _incomingAudioController.close();
    _toolCallController.close();
    _toolResultController.close();
    super.dispose();
  }
}
