import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
  group('VoiceAgentConfig Tests', () {
    test('Resolves WebSocket URI with query parameters and token', () async {
      final config = VoiceAgentConfig(
        serverUrl: 'wss://api.example.com/voice',
        token: 'test_token',
        queryParameters: {'env': 'prod'},
      );

      final uri = await config.resolveUri();
      expect(uri.scheme, 'wss');
      expect(uri.host, 'api.example.com');
      expect(uri.queryParameters['token'], 'test_token');
      expect(uri.queryParameters['env'], 'prod');
    });

    test('Resolves Bearer authorization header', () async {
      final config = VoiceAgentConfig(
        serverUrl: 'wss://api.example.com/voice',
        token: 'test_token_abc',
      );

      final headers = await config.resolveHeaders();
      expect(headers['Authorization'], 'Bearer test_token_abc');
    });
  });

  group('VoiceAgentProtocol Tests', () {
    const protocol = DefaultJsonProtocol();

    test('Parses transcript incoming JSON', () {
      const rawJson = '{"type":"transcript","role":"assistant","text":"Hello, how can I help?"}';
      final event = protocol.parseIncoming(rawJson);

      expect(event, isA<IncomingTranscriptEvent>());
      final transcript = (event as IncomingTranscriptEvent).message;
      expect(transcript.role, VoiceRole.assistant);
      expect(transcript.text, 'Hello, how can I help?');
    });

    test('Parses state incoming JSON', () {
      const rawJson = '{"type":"state","state":"speaking"}';
      final event = protocol.parseIncoming(rawJson);

      expect(event, isA<IncomingStateEvent>());
      final stateEvent = event as IncomingStateEvent;
      expect(stateEvent.state, VoiceAgentState.speaking);
    });
  });
}
