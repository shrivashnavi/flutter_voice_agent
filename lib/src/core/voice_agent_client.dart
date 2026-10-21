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

/// The reactive client for real-time Voice Agent conversations.
///
/// Features native microphone speech recognition (STT) and voice speech synthesis (TTS)
/// so the agent genuinely listens to the user's real queries and speaks back out loud.
class VoiceAgentClient extends ChangeNotifier {
  /// The active connection configuration.
  final VoiceAgentConfig config;

  /// The protocol adapter used to encode and decode WebSocket messages.
  final VoiceAgentProtocol protocol;

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _speech = SpeechToText();
  final Map<String, VoiceAgentTool> _tools = {};
  VoiceAgentToolCall? _pendingConfirmation;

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
    this.protocol = const DefaultJsonProtocol(),
  }) : config = config ?? const VoiceAgentConfig() {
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

      dev.log('VoiceAgentClient: Connecting to $uri', name: 'VoiceAgent');

      _channel = WebSocketChannel.connect(
        uri,
        protocols: headers.isEmpty ? null : null,
      );

      await _channel?.ready;

      _reconnectAttempts = 0;
      updateState(VoiceAgentState.idle);
      await _initSpeech();

      final handshake = protocol.formatHandshake(config);
      if (handshake != null) {
        _channel?.sink.add(handshake);
      }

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
        final event = protocol.parseIncoming(message);
        if (event == null) return;

        if (event is IncomingTranscriptEvent) {
          emitTranscript(event.message);
          if (event.message.isAssistant && event.message.text.isNotEmpty) {
            speak(event.message.text);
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
        } else if (event is IncomingErrorEvent) {
          emitError(event.message);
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

  /// Handles incoming tool call execution with error boundary and optional user confirmation.
  Future<void> handleToolCall(VoiceAgentToolCall call) async {
    if (!_toolCallController.isClosed) {
      _toolCallController.add(call);
    }
    final tool = _tools[call.name];

    if (tool == null) {
      final notFoundResult = VoiceAgentToolResult(
        toolCallId: call.id,
        name: call.name,
        isSuccess: false,
        error: 'Tool "${call.name}" is not registered on this client.',
      );
      _sendToolResult(notFoundResult);
      final msg = 'Tool "${call.name.replaceAll('_', ' ')}" is not available.';
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: msg,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.speaking);
      await speak(msg);
      return;
    }

    if (tool.requiresConfirmation) {
      _pendingConfirmation = call;
      final prompt = tool.confirmationMessage ??
          'Should I proceed with ${call.name.replaceAll('_', ' ')}?';
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: prompt,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.speaking);
      await speak(prompt);
      if (!_isDisposed) {
        notifyListeners();
      }
      return;
    }

    await executeTool(call);
  }

  /// Confirms or cancels a pending tool call requiring user authorization.
  Future<void> confirmTool(VoiceAgentToolCall call, bool isConfirmed) async {
    if (_pendingConfirmation?.id != call.id) return;
    final targetCall = _pendingConfirmation!;
    _pendingConfirmation = null;
    if (!_isDisposed) {
      notifyListeners();
    }

    if (!isConfirmed) {
      final cancelledResult = VoiceAgentToolResult(
        toolCallId: targetCall.id,
        name: targetCall.name,
        isSuccess: false,
        error: 'User declined to authorize action "${targetCall.name}".',
      );
      _sendToolResult(cancelledResult);
      final cancelMsg = 'Cancelled ${targetCall.name.replaceAll('_', ' ')}.';
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: cancelMsg,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.speaking);
      await speak(cancelMsg);
      return;
    }

    await executeTool(targetCall.copyWith(isConfirmed: true));
  }

  /// Executes a registered tool and reports its result back to the server.
  Future<VoiceAgentToolResult> executeTool(VoiceAgentToolCall call) async {
    final tool = _tools[call.name];
    if (tool == null) {
      return VoiceAgentToolResult(
        toolCallId: call.id,
        name: call.name,
        isSuccess: false,
        error: 'Tool "${call.name}" not found.',
      );
    }

    dev.log('Executing action tool: ${call.name} with args: ${call.arguments}',
        name: 'VoiceAgent');

    try {
      final output = await tool.handler(call.arguments);
      final result = VoiceAgentToolResult(
        toolCallId: call.id,
        name: call.name,
        result: output,
        isSuccess: true,
      );
      _sendToolResult(result);

      final replyText = output.toString();
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: replyText,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.speaking);
      await speak(replyText);
      return result;
    } catch (e, stack) {
      dev.log('Error executing tool ${call.name}: $e',
          name: 'VoiceAgent', error: e, stackTrace: stack);
      final errorMsg = 'Failed to execute ${call.name.replaceAll('_', ' ')}: $e';
      final result = VoiceAgentToolResult(
        toolCallId: call.id,
        name: call.name,
        isSuccess: false,
        error: e.toString(),
      );
      _sendToolResult(result);
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.assistant,
          text: errorMsg,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.speaking);
      await speak(errorMsg);
      return result;
    }
  }

  void _sendToolResult(VoiceAgentToolResult result) {
    if (!_toolResultController.isClosed) {
      _toolResultController.add(result);
    }
    final formatted = protocol.formatToolResult(result);
    if (formatted != null && _channel != null) {
      _channel?.sink.add(formatted);
    }
  }

  /// Sends raw audio bytes (PCM) recorded from local microphone.
  void sendAudio(List<int> pcmBytes) {
    if (_isMuted) return;

    if (_state != VoiceAgentState.listening) {
      updateState(VoiceAgentState.listening);
    }

    if (config.isRemote && _channel != null && _state.isConnected) {
      final formatted = protocol.formatAudioChunk(pcmBytes);
      _channel?.sink.add(formatted);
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
      final msg = protocol.formatInterrupt();
      if (msg != null) {
        _channel?.sink.add(msg);
      }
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
    updateState(VoiceAgentState.thinking);

    if (config.isRemote && _channel != null && _state.isConnected) {
      final msg = protocol.formatTextMessage(text);
      if (msg != null) {
        _channel?.sink.add(msg);
      }
    } else {
      _processStandaloneQuery(text);
    }
  }

  Future<void> _processStandaloneQuery(String userQuery) async {
    final intent = VoiceAgentIntentEngine.resolveIntent(
      userQuery: userQuery,
      availableTools: _tools,
      pendingConfirmation: _pendingConfirmation,
    );

    // If answering an active confirmation
    if (intent.isConfirmation && _pendingConfirmation != null) {
      await confirmTool(
        _pendingConfirmation!,
        intent.confirmationValue ?? false,
      );
      return;
    }

    // If user command resolved to an action tool
    if (intent.hasToolCall) {
      await handleToolCall(intent.toolCall!);
      return;
    }

    // Direct conversational, math, clock, or capabilities reply
    final reply = intent.directReply ??
        'I processed "$userQuery". How else can I assist?';

    emitTranscript(
      VoiceAgentMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        role: VoiceRole.assistant,
        text: reply,
        timestamp: DateTime.now(),
      ),
    );
    updateState(VoiceAgentState.speaking);
    await speak(reply);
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
      if (_channel != null && _state.isConnected) {
        final ping = protocol.formatPing();
        if (ping != null) {
          _channel?.sink.add(ping);
        }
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
