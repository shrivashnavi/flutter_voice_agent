import 'dart:convert';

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
    test('OpenAI Realtime preset uses header auth and its protocol', () async {
      final config = VoiceAgentConfig.openAI(apiKey: 'sk-test12345');
      expect(config.serverUrl, contains('api.openai.com/v1/realtime'));
      expect(config.protocol, isA<OpenAIRealtimeProtocol>());
      final headers = await config.resolveHeaders();
      expect(headers['Authorization'], 'Bearer sk-test12345');
      final uri = await config.resolveUri();
      expect(uri.toString(), isNot(contains('sk-test12345')));
    });

    test('Gemini Live preset configures URL, key and protocol', () async {
      final config = VoiceAgentConfig.gemini(apiKey: 'gemini-key-xyz');
      expect(config.serverUrl, contains('generativelanguage.googleapis.com'));
      expect(config.protocol, isA<GeminiLiveProtocol>());
      final uri = await config.resolveUri();
      expect(uri.queryParameters['key'], 'gemini-key-xyz');
    });

    test('ElevenLabs preset configures URL, agent ID and protocol', () {
      final config = VoiceAgentConfig.elevenLabs(agentId: 'agent_abc');
      expect(config.serverUrl, contains('api.elevenlabs.io/v1/convai'));
      expect(config.serverUrl, contains('agent_id=agent_abc'));
      expect(config.protocol, isA<ElevenLabsProtocol>());
    });

    test('Client picks up the protocol from the config preset', () {
      final client = VoiceAgentClient(
        config: VoiceAgentConfig.openAI(apiKey: 'sk-test'),
      );
      expect(client.protocol, isA<OpenAIRealtimeProtocol>());
    });
  });

  group('Tool confirmation', () {
    test('Waits for a spoken yes before running a sensitive tool', () async {
      var called = false;
      final client = VoiceAgentClient(
        config: VoiceAgentConfig(tools: [
          StandardDeviceTools.phoneCall(
            requiresConfirmation: true,
            onCall: (target, isPhone) async {
              called = true;
              return 'Calling $target';
            },
          ),
        ]),
      );

      final pending = client.handleToolCall(const VoiceAgentToolCall(
        id: 'c1',
        name: 'make_phone_call',
        arguments: {'target': 'Mom'},
      ));
      await Future<void>.delayed(Duration.zero);
      expect(called, isFalse);
      expect(client.pendingConfirmation?.id, 'c1');

      client.sendText('yes go ahead');
      final result = await pending;
      expect(called, isTrue);
      expect(result.isSuccess, isTrue);
      expect(client.pendingConfirmation, isNull);
    });

    test('Declining returns a failed result without running the tool',
        () async {
      var called = false;
      final client = VoiceAgentClient(
        config: VoiceAgentConfig(tools: [
          StandardDeviceTools.phoneCall(
            requiresConfirmation: true,
            onCall: (target, isPhone) async {
              called = true;
              return 'Calling $target';
            },
          ),
        ]),
      );

      const call = VoiceAgentToolCall(
        id: 'c2',
        name: 'make_phone_call',
        arguments: {'target': 'Mom'},
      );
      final pending = client.handleToolCall(call);
      await Future<void>.delayed(Duration.zero);
      await client.confirmTool(call, false);
      final result = await pending;
      expect(called, isFalse);
      expect(result.isSuccess, isFalse);
    });
  });

  group('Provider protocols', () {
    final tool = VoiceAgentTool(
      name: 'create_note',
      description: 'Creates a note',
      handler: (args) async => 'ok',
    );

    test('OpenAI handshake declares flat function tools', () {
      final protocol = OpenAIRealtimeProtocol(instructions: 'Be brief');
      final handshake =
          jsonDecode(protocol.formatHandshake(VoiceAgentConfig(tools: [tool])));
      expect(handshake['type'], 'session.update');
      expect(handshake['session']['type'], 'realtime');
      expect(handshake['session']['output_modalities'], ['text']);
      expect(handshake['session']['tools'][0]['name'], 'create_note');
    });

    test('OpenAI streams text deltas then a final transcript', () {
      final protocol = OpenAIRealtimeProtocol();
      final partial = protocol.parseIncoming(jsonEncode({
        'type': 'response.output_text.delta',
        'item_id': 'item_1',
        'delta': 'Hel',
      })) as IncomingTranscriptEvent;
      expect(partial.message.text, 'Hel');
      expect(partial.message.isFinal, isFalse);

      final done = protocol.parseIncoming(jsonEncode({
        'type': 'response.output_text.done',
        'item_id': 'item_1',
        'text': 'Hello',
      })) as IncomingTranscriptEvent;
      expect(done.message.text, 'Hello');
      expect(done.message.isFinal, isTrue);
    });

    test('OpenAI requests one response after all tool outputs', () {
      final protocol = OpenAIRealtimeProtocol();
      final events = protocol.parseIncomingAll(jsonEncode({
        'type': 'response.done',
        'response': {
          'output': [
            {
              'type': 'function_call',
              'call_id': 'a',
              'name': 'create_note',
              'arguments': '{"title":"x"}',
            },
            {
              'type': 'function_call',
              'call_id': 'b',
              'name': 'create_note',
              'arguments': '{}',
            },
          ],
        },
      }));
      expect(events, hasLength(2));
      final first = (events.first as IncomingToolCallEvent).toolCall;
      expect(first.arguments['title'], 'x');

      final out1 = protocol.formatToolResult(const VoiceAgentToolResult(
          toolCallId: 'a', name: 'create_note', result: 'done'));
      expect(out1, isA<String>());
      final out2 = protocol.formatToolResult(const VoiceAgentToolResult(
          toolCallId: 'b', name: 'create_note', result: 'done'));
      expect(out2, isA<List>());
      expect(jsonDecode((out2 as List).last)['type'], 'response.create');
    });

    test('Gemini parses tool calls and transcripts from binary frames', () {
      final protocol = GeminiLiveProtocol(model: 'gemini-3.8-live');
      final handshake =
          jsonDecode(protocol.formatHandshake(VoiceAgentConfig(tools: [tool])));
      expect(handshake['setup']['model'], 'models/gemini-3.8-live');
      expect(handshake['setup']['tools'][0]['functionDeclarations'][0]['name'],
          'create_note');

      final toolEvents = protocol.parseIncomingAll(utf8.encode(jsonEncode({
        'toolCall': {
          'functionCalls': [
            {
              'id': 'f1',
              'name': 'create_note',
              'args': {'title': 'x'},
            },
          ],
        },
      })));
      expect((toolEvents.single as IncomingToolCallEvent).toolCall.id, 'f1');

      protocol.parseIncomingAll(jsonEncode({
        'serverContent': {
          'outputTranscription': {'text': 'Hi '},
        },
      }));
      final finalEvents = protocol.parseIncomingAll(jsonEncode({
        'serverContent': {
          'outputTranscription': {'text': 'there'},
          'turnComplete': true,
        },
      }));
      final last = finalEvents.last as IncomingTranscriptEvent;
      expect(last.message.text, 'Hi there');
      expect(last.message.isFinal, isTrue);
    });

    test('ElevenLabs answers pings and maps client tool calls', () {
      const protocol = ElevenLabsProtocol();
      final ping = protocol.parseIncoming(jsonEncode({
        'type': 'ping',
        'ping_event': {'event_id': 7},
      })) as IncomingPingEvent;
      expect(jsonDecode(ping.reply), {'type': 'pong', 'event_id': 7});

      final call = protocol.parseIncoming(jsonEncode({
        'type': 'client_tool_call',
        'client_tool_call': {
          'tool_name': 'create_note',
          'tool_call_id': 't1',
          'parameters': {'title': 'x'},
        },
      })) as IncomingToolCallEvent;
      expect(call.toolCall.name, 'create_note');

      final result = jsonDecode(protocol.formatToolResult(
          const VoiceAgentToolResult(
              toolCallId: 't1', name: 'create_note', result: 'saved')));
      expect(result['type'], 'client_tool_result');
      expect(result['is_error'], isFalse);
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
