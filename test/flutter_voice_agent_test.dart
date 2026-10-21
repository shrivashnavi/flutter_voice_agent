import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceAgentTool Tests', () {
    test('Serializes tool to OpenAI/HuggingFace function schema', () {
      final tool = VoiceAgentTool(
        name: 'create_note',
        description: 'Creates a note',
        parameters: {
          'type': 'object',
          'properties': {
            'title': {'type': 'string'},
          },
        },
        handler: (args) async => 'Saved note: ${args['title']}',
      );

      final schema = tool.toFunctionSchema();
      expect(schema['type'], 'function');
      expect(schema['function']['name'], 'create_note');
      expect(schema['function']['description'], 'Creates a note');
      expect(schema['function']['parameters']['properties']['title']['type'],
          'string');
    });

    test('Executes registered tool and returns result', () async {
      bool noteCreated = false;
      final noteTool = StandardDeviceTools.createNote(
        onSave: (title, content) async {
          noteCreated = true;
          return 'Note created: $title';
        },
      );

      final client = VoiceAgentClient(
        config: VoiceAgentConfig(
          serverUrl: 'wss://api.example.com/voice',
          tools: [noteTool],
        ),
      );

      const call = VoiceAgentToolCall(
        id: 'call_1',
        name: 'create_note',
        arguments: {'title': 'Shopping', 'content': 'Apples and Oranges'},
      );

      final result = await client.executeTool(call);
      expect(noteCreated, isTrue);
      expect(result.isSuccess, isTrue);
      expect(result.result, 'Note created: Shopping');
    });

    test('Executes app navigation tool', () async {
      String currentRoute = 'home';
      final navTool = StandardDeviceTools.appNavigation(
        onNavigate: (destination) async {
          currentRoute = destination;
          return 'Navigated to $destination';
        },
      );

      final client = VoiceAgentClient(
        config: VoiceAgentConfig(
            serverUrl: 'wss://api.example.com', tools: [navTool]),
      );

      const call = VoiceAgentToolCall(
        id: 'nav_1',
        name: 'navigate_to_screen',
        arguments: {'destination': 'settings'},
      );

      final result = await client.executeTool(call);
      expect(currentRoute, 'settings');
      expect(result.isSuccess, isTrue);
    });
  });

  group('VoiceAgentConfig Big 5 Provider Tests', () {
    test('OpenAI Realtime preset configures correct URL and headers', () async {
      final config = VoiceAgentConfig.openAI(apiKey: 'sk-test12345');
      expect(config.serverUrl, contains('api.openai.com/v1/realtime'));
      final headers = await config.resolveHeaders();
      expect(headers['Authorization'], 'Bearer sk-test12345');
      expect(headers['OpenAI-Beta'], 'realtime=v1');
    });

    test('Gemini Live preset configures correct URL and key', () async {
      final config = VoiceAgentConfig.gemini(apiKey: 'gemini-key-xyz');
      expect(config.serverUrl, contains('generativelanguage.googleapis.com'));
      expect(config.serverUrl, contains('key=gemini-key-xyz'));
    });

    test('ElevenLabs preset configures correct URL and agent ID', () async {
      final config = VoiceAgentConfig.elevenLabs(
          agentId: 'agent_abc', apiKey: 'xi_key_123');
      expect(config.serverUrl, contains('api.elevenlabs.io/v1/convai'));
      expect(config.serverUrl, contains('agent_id=agent_abc'));
      final headers = await config.resolveHeaders();
      expect(headers['xi-api-key'], 'xi_key_123');
    });
  });

  group('VoiceAgentProtocol Tests', () {
    const protocol = DefaultJsonProtocol();

    test('Parses transcript incoming JSON', () {
      const rawJson =
          '{"type":"transcript","role":"assistant","text":"Hello, how can I help?"}';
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
