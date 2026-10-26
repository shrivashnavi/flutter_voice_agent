# flutter_voice_agent

[![pub package](https://img.shields.io/pub/v/flutter_voice_agent.svg)](https://pub.dev/packages/flutter_voice_agent)
[![CI](https://github.com/shrivashnavi/flutter_voice_agent/actions/workflows/ci.yml/badge.svg)](https://github.com/shrivashnavi/flutter_voice_agent/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Add a voice assistant that **takes actions** to any Flutter app: notes, calendar events, phone calls, orders, navigation, or any function you register. It comes with a drop-in animated UI and works three ways:

| Mode | You provide | Brain |
|---|---|---|
| **Standalone** | Nothing | Built-in on-device intent engine (no network, no API key) |
| **Hugging Face** | An HF access token | Any chat model with tool calling via HF Inference Providers |
| **Backend** | A WebSocket URL or provider key | OpenAI Realtime, Gemini Live, ElevenLabs Agents, or your own server |

In every mode, the same tools, confirmation flow, and UI work unchanged.

---

## Features

- **Tool calling (`VoiceAgentTool`)**: register Dart functions the agent can call, described with JSON Schema.
- **Confirmation for sensitive actions**: tools with `requiresConfirmation` pause until the user says yes or taps *Confirm*. Phone calls and orders confirm by default.
- **Ready-made tools (`StandardDeviceTools`)**: notes, calendar, phone calls, orders, order status, app launching, and in-app navigation. You supply the implementation callback.
- **Speech in and out**: on-device speech recognition (`speech_to_text`) and speech synthesis (`flutter_tts`).
- **Drop-in UI**: `VoiceAgentView` (full screen), `VoiceAgentSheet` (bottom sheet), `VoiceAgentFloatingOverlay` (draggable bubble), `VoiceAgentOrb`, and `VoiceWaveformVisualizer`.
- **Provider presets**: `VoiceAgentConfig.openAI`, `.gemini`, `.elevenLabs`, and `.huggingFaceSpace`, each paired with the right wire protocol.
- **Pluggable protocol**: implement `VoiceAgentProtocol` to talk to any custom backend.
- **Reconnects and keep-alive** for WebSocket backends.

---

## Install

```yaml
dependencies:
  flutter_voice_agent: ^0.1.0
```

### Permissions

**Android** (`android/app/src/main/AndroidManifest.xml`):

```xml
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.INTERNET"/>
<queries>
  <intent>
    <action android:name="android.speech.RecognitionService" />
  </intent>
</queries>
```

**iOS** (`ios/Runner/Info.plist`):

```xml
<key>NSMicrophoneUsageDescription</key>
<string>The voice assistant listens to your requests.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>Your speech is converted to text to understand your requests.</string>
```

---

## Quick start: standalone (no backend, no key)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

final client = VoiceAgentClient(
  config: VoiceAgentConfig(
    tools: [
      StandardDeviceTools.createNote(
        onSave: (title, content) async => 'Saved "$title".',
      ),
      StandardDeviceTools.phoneCall(
        onCall: (target, isPhone) async => 'Calling $target...',
      ),
    ],
  ),
);

await client.connect();
VoiceAgentSheet.show(context: context, controller: client);
```

Say *"take a note buy milk"* or *"call Mom"*. The second one asks for confirmation first.

The standalone engine matches keywords. It handles the standard tools, simple math, and the time and date, but it is not a language model. For open-ended conversation, use one of the modes below.

---

## Hugging Face

```dart
final client = HuggingFaceVoiceClient(
  hfConfig: HuggingFaceConfig(
    apiKey: 'hf_...',
    llmModel: 'meta-llama/Llama-3.1-8B-Instruct',
    systemPrompt: 'You are a concise assistant for my shopping app.',
    tools: [
      StandardDeviceTools.checkOrderStatus(onCheck: (id) async => 'Order $id has shipped.'),
    ],
  ),
);
await client.connect();
```

Requests go to the [Inference Providers](https://huggingface.co/docs/inference-providers) router, so pick a model that a provider serves with tool calling. Set `customEndpointUrl` to use a dedicated Inference Endpoint instead. Replies are spoken with the device voice unless you set `ttsModel`.

---

## Backend providers

```dart
// OpenAI Realtime
final client = VoiceAgentClient(
  config: VoiceAgentConfig.openAI(
    apiKey: openAiKey,
    instructions: 'You are a helpful assistant.',
    tools: myTools,
  ),
);

// Gemini Live
VoiceAgentConfig.gemini(apiKey: geminiKey, tools: myTools);

// ElevenLabs Agents (declare the same client tools in the agent dashboard)
VoiceAgentConfig.elevenLabs(agentId: 'agent_...', tools: myTools);
// Private agents: fetch a signed URL on your server and pass it instead
VoiceAgentConfig.elevenLabs(signedUrl: signedUrlFromYourBackend, tools: myTools);
```

How it works in 0.1.0: the device recognizes speech, sends the text to the provider, receives the reply text and tool calls, and speaks the reply with the device voice. Audio sent by the provider is also emitted on `client.incomingAudioStream`. To play that audio yourself, set `speakAssistantReplies: false`. Streaming raw microphone audio with `client.sendAudio(pcmBytes)` is supported by every protocol, but you capture the audio yourself (for example with the `record` package).

> **Keep API keys off the device in production.** Shipping a provider key inside an app exposes it. Use the presets for prototyping. For release builds, issue short-lived tokens from your server (`tokenProvider`) or proxy the connection. Browsers cannot send WebSocket headers, so on Flutter Web always go through your own backend.

### Your own server

```dart
final client = VoiceAgentClient(
  config: VoiceAgentConfig(
    serverUrl: 'wss://api.example.com/voice-agent',
    tokenProvider: () => myAuth.getFreshToken(),
    tools: myTools,
  ),
);
```

The default `DefaultJsonProtocol` uses these JSON messages:

| Direction | Message |
|---|---|
| client → server | `{"type":"session.init","audio_config":{...},"tools":[...],"metadata":{...}}` |
| client → server | `{"type":"user.text","text":"..."}` |
| client → server | `{"type":"tool_result","tool_call_id":"...","name":"...","result":"...","is_success":true}` |
| client → server | `{"type":"session.interrupt"}`, `{"type":"ping"}`, binary PCM audio frames |
| server → client | `{"type":"transcript","role":"assistant","text":"...","is_final":true}` |
| server → client | `{"type":"tool_call","id":"...","name":"...","arguments":{...}}` |
| server → client | `{"type":"state","state":"thinking"}`, `{"type":"error","message":"..."}`, binary or `{"type":"audio","data":"<base64>"}` |

To use a different format, subclass `VoiceAgentProtocol` and pass it as `protocol:`.

---

## Custom tools

```dart
VoiceAgentTool(
  name: 'place_order',
  description: 'Places an order for an item in the store.',
  parameters: {
    'type': 'object',
    'properties': {
      'item': {'type': 'string', 'description': 'The product to order'},
      'quantity': {'type': 'integer'},
    },
    'required': ['item'],
  },
  requiresConfirmation: true,
  confirmationMessage: 'Place this order?',
  handler: (args) async {
    final id = await shop.order(args['item'], args['quantity'] ?? 1);
    return 'Order placed. Your order ID is $id.';
  },
);
```

---

## Listening to the agent

`VoiceAgentClient` is a `ChangeNotifier` and also exposes streams:

```dart
client.stateStream.listen((state) => ...);       // idle, listening, thinking, speaking...
client.transcriptStream.listen((message) => ...); // user and assistant text, partial and final
client.toolCallStream.listen((call) => ...);
client.toolResultStream.listen((result) => ...);
client.errorStream.listen((error) => ...);
```

---

## Roadmap

- Built-in microphone PCM capture and playback of provider audio
- Conversation memory for the standalone engine
- On-device LLM for fully offline agents
- MCP tool servers

Issues and pull requests are welcome.

## License

MIT
