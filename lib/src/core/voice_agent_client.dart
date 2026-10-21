import 'dart:async';
import 'dart:developer' as dev;
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../protocol/default_json_protocol.dart';
import '../protocol/voice_agent_protocol.dart';
import 'voice_agent_config.dart';
import 'voice_agent_message.dart';
import 'voice_agent_state.dart';

/// The headless, reactive client for connecting and streaming with any real-time Voice Agent backend.
class VoiceAgentClient extends ChangeNotifier {
  /// The active connection configuration.
  final VoiceAgentConfig config;

  /// The protocol adapter used to encode and decode WebSocket messages.
  final VoiceAgentProtocol protocol;

  WebSocketChannel? _channel;
  StreamSubscription? _channelSubscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  bool _isManuallyClosed = false;
  bool _isMuted = false;

  VoiceAgentState _state = VoiceAgentState.disconnected;
  double _currentAudioLevel = 0.0;

  // Stream controllers
  final _stateController = StreamController<VoiceAgentState>.broadcast();
  final _transcriptController = StreamController<VoiceAgentMessage>.broadcast();
  final _audioLevelController = StreamController<double>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _incomingAudioController = StreamController<List<int>>.broadcast();

  /// Creates a [VoiceAgentClient] instance.
  VoiceAgentClient({
    required this.config,
    this.protocol = const DefaultJsonProtocol(),
  });

  /// Current reactive state of the voice agent.
  VoiceAgentState get state => _state;

  /// Whether the local microphone is currently muted.
  bool get isMuted => _isMuted;

  /// Current audio volume level (0.0 to 1.0).
  double get currentAudioLevel => _currentAudioLevel;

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

  /// Connects to the remote Voice Agent backend.
  Future<void> connect() async {
    if (_state == VoiceAgentState.connecting || _state.isConnected) {
      return;
    }

    _isManuallyClosed = false;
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

      // Send initial handshake payload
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
      (message) {
        final event = protocol.parseIncoming(message);
        if (event == null) return;

        if (event is IncomingTranscriptEvent) {
          emitTranscript(event.message);
        } else if (event is IncomingStateEvent) {
          updateState(event.state);
        } else if (event is IncomingAudioEvent) {
          emitIncomingAudio(event.audioBytes);
          if (_state != VoiceAgentState.speaking) {
            updateState(VoiceAgentState.speaking);
          }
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

  /// Sends raw audio bytes (PCM) recorded from local microphone.
  void sendAudio(List<int> pcmBytes) {
    if (_isMuted || _channel == null || !_state.isConnected) return;

    if (_state != VoiceAgentState.listening) {
      updateState(VoiceAgentState.listening);
    }

    final formatted = protocol.formatAudioChunk(pcmBytes);
    _channel?.sink.add(formatted);
  }

  /// Manually triggers an interruption (barge-in) to cut off agent speaking.
  void interrupt() {
    if (_channel == null || !_state.isConnected) return;

    updateState(VoiceAgentState.interrupted);
    final msg = protocol.formatInterrupt();
    if (msg != null) {
      _channel?.sink.add(msg);
    }

    // Return to listening state after short pause
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_state == VoiceAgentState.interrupted) {
        updateState(VoiceAgentState.listening);
      }
    });
  }

  /// Sends a text message or user prompt to the agent.
  void sendText(String text) {
    if (_channel == null || !_state.isConnected) return;

    final msg = protocol.formatTextMessage(text);
    if (msg != null) {
      _channel?.sink.add(msg);
      emitTranscript(
        VoiceAgentMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: VoiceRole.user,
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      updateState(VoiceAgentState.thinking);
    }
  }

  /// Updates the normalized audio decibel level (0.0 to 1.0) for visualizer widgets.
  void updateAudioLevel(double level) {
    _currentAudioLevel = level.clamp(0.0, 1.0);
    _audioLevelController.add(_currentAudioLevel);
    notifyListeners();
  }

  /// Toggles or updates the microphone mute state.
  void setMuted(bool muted) {
    _isMuted = muted;
    notifyListeners();
  }

  /// Updates the current reactive agent state.
  @protected
  void updateState(VoiceAgentState newState) {
    if (_state == newState) return;
    _state = newState;
    _stateController.add(newState);
    notifyListeners();
  }

  /// Emits an incoming message to the transcript stream.
  @protected
  void emitTranscript(VoiceAgentMessage message) {
    _transcriptController.add(message);
  }

  /// Emits an error event to the error stream.
  @protected
  void emitError(String error) {
    _errorController.add(error);
  }

  /// Emits audio bytes to the incoming audio stream.
  @protected
  void emitIncomingAudio(List<int> bytes) {
    _incomingAudioController.add(bytes);
  }

  /// Disconnects from the Voice Agent backend and cleans up connections.
  Future<void> disconnect() async {
    _isManuallyClosed = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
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
    disconnect();
    _stateController.close();
    _transcriptController.close();
    _audioLevelController.close();
    _errorController.close();
    _incomingAudioController.close();
    super.dispose();
  }
}
