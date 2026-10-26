import 'dart:developer' as dev;

import 'package:web_socket_channel/web_socket_channel.dart';

/// Opens a WebSocket in the browser, which cannot send custom handshake headers.
WebSocketChannel connectWebSocket(Uri uri, Map<String, String> headers) {
  if (headers.isNotEmpty) {
    dev.log(
        'Browsers cannot send WebSocket headers; ${headers.keys.join(', ')} '
        'ignored. Pass credentials through your own backend or the URL.',
        name: 'VoiceAgent');
  }
  return WebSocketChannel.connect(uri);
}
