import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Sends auth headers and round-trips a tool call over WebSocket',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final authHeader = Completer<String?>();
    final toolResult = Completer<Map<String, dynamic>>();

    server.listen((request) async {
      authHeader.complete(request.headers.value('authorization'));
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((frame) {
        final message = jsonDecode(frame as String) as Map<String, dynamic>;
        if (message['type'] == 'session.init') {
          socket.add(jsonEncode({
            'type': 'tool_call',
            'id': 'call_1',
            'name': 'create_note',
            'arguments': {'title': 'Groceries', 'content': 'milk'},
          }));
        } else if (message['type'] == 'tool_result') {
          toolResult.complete(message);
        }
      });
    });

    final client = VoiceAgentClient(
      config: VoiceAgentConfig(
        serverUrl: 'ws://127.0.0.1:${server.port}/agent',
        headers: const {'Authorization': 'Bearer secret-token'},
        pingInterval: null,
        tools: [
          StandardDeviceTools.createNote(
            onSave: (title, content) async => 'Saved $title',
          ),
        ],
      ),
    );

    await client.connect();
    expect(await authHeader.future, 'Bearer secret-token');

    final result = await toolResult.future.timeout(const Duration(seconds: 5));
    expect(result['tool_call_id'], 'call_1');
    expect(result['is_success'], isTrue);
    expect(result['result'], 'Saved Groceries');

    await client.disconnect();
    await server.close(force: true);
  });
}
