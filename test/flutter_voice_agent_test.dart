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

  group('VoiceAgentIntentEngine Tests', () {
    final tools = {
      'create_note': StandardDeviceTools.createNote(
        onSave: (title, content) async => 'Created note: "$content"',
      ),
      'open_application': StandardDeviceTools.launchApp(
        onLaunch: (appName) async => 'Opening $appName now.',
      ),
      'make_phone_call': StandardDeviceTools.phoneCall(
        onCall: (target, isPhone) async => 'Calling $target...',
      ),
      'schedule_calendar_event': StandardDeviceTools.calendarSchedule(
        onSchedule: (title, time, dur) async => 'Scheduled $title',
      ),
      'place_order': StandardDeviceTools.placeOrder(
        onPlaceOrder: (item, qty, inst) async => 'Ordered $qty x $item',
      ),
      'check_order_status': StandardDeviceTools.checkOrderStatus(
        onCheck: (id) async => 'Status of $id',
      ),
    };

    test('Resolves create note intent and extracts clean content', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'take notes buy milk',
        availableTools: tools,
      );
      expect(res.hasToolCall, isTrue);
      expect(res.toolCall!.name, 'create_note');
      expect(res.toolCall!.arguments['content'], 'buy milk');
    });

    test('Resolves open application intent', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'open calendar',
        availableTools: tools,
      );
      expect(res.hasToolCall, isTrue);
      expect(res.toolCall!.name, 'open_application');
      expect(res.toolCall!.arguments['target'], 'Calendar');
    });

    test('Resolves phone call intent with numeric digits', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'call 9876543210',
        availableTools: tools,
      );
      expect(res.hasToolCall, isTrue);
      expect(res.toolCall!.name, 'make_phone_call');
      expect(res.toolCall!.arguments['target'], '9876543210');
      expect(res.toolCall!.arguments['is_phone_number'], isTrue);
    });

    test('Resolves place order intent with quantity', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'order 2 pizzas',
        availableTools: tools,
      );
      expect(res.hasToolCall, isTrue);
      expect(res.toolCall!.name, 'place_order');
      expect(res.toolCall!.arguments['item'], 'Pizzas');
      expect(res.toolCall!.arguments['quantity'], 2);
    });

    test('Evaluates math addition query directly', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'what is 25 plus 14',
        availableTools: tools,
      );
      expect(res.hasReply, isTrue);
      expect(res.directReply, contains('39'));
    });

    test('Resolves time query directly', () {
      final res = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'what time is it',
        availableTools: tools,
      );
      expect(res.hasReply, isTrue);
      expect(res.directReply, contains('The current time is'));
    });

    test('Resolves pending confirmation with yes and no', () {
      const call = VoiceAgentToolCall(
        id: 'call_1',
        name: 'make_phone_call',
        arguments: {'target': 'Mom'},
      );
      final resYes = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'yes proceed',
        availableTools: tools,
        pendingConfirmation: call,
      );
      expect(resYes.isConfirmation, isTrue);
      expect(resYes.confirmationValue, isTrue);

      final resNo = VoiceAgentIntentEngine.resolveIntent(
        userQuery: 'no cancel',
        availableTools: tools,
        pendingConfirmation: call,
      );
      expect(resNo.isConfirmation, isTrue);
      expect(resNo.confirmationValue, isFalse);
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
