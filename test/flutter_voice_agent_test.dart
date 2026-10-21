import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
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

    test('Requires confirmation for sensitive actions like phone calls',
        () async {
      final callTool = StandardDeviceTools.phoneCall(
        requiresConfirmation: true,
        onCall: (target, isPhone) async => 'Calling $target',
      );

      final client = VoiceAgentClient(
        config: VoiceAgentConfig(
          serverUrl: 'wss://api.example.com/voice',
          tools: [callTool],
        ),
      );

      const call = VoiceAgentToolCall(
        id: 'call_phone_1',
        name: 'make_phone_call',
        arguments: {'target': '+1234567890'},
      );

      await client.handleToolCall(call);
      expect(client.pendingConfirmation, isNotNull);
      expect(client.pendingConfirmation?.id, 'call_phone_1');

      // User confirms
      await client.confirmTool(call, true);
      expect(client.pendingConfirmation, isNull);
    });
  });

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

    test('Hugging Face Space config formats WebSocket URL properly', () async {
      final config = VoiceAgentConfig.huggingFaceSpace(
        spaceName: 'deepmind/voice-bot',
        hfToken: 'hf_test123',
      );

      expect(config.serverUrl, 'wss://deepmind-voice-bot.hf.space/ws');
      final headers = await config.resolveHeaders();
      expect(headers['Authorization'], 'Bearer hf_test123');
    });
  });

  group('HuggingFaceConfig Tests', () {
    test('Defaults to Meta-Llama-3 and Whisper', () {
      const hfConfig = HuggingFaceConfig(apiKey: 'hf_sample_key');
      expect(hfConfig.llmModel, 'meta-llama/Meta-Llama-3-8B-Instruct');
      expect(hfConfig.sttModel, 'openai/whisper-large-v3-turbo');
      expect(hfConfig.ttsModel, 'facebook/mms-tts-eng');
      expect(hfConfig.effectiveBaseUrl,
          'https://router.huggingface.co/hf-inference');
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
