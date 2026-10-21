# Flutter Voice Agent 🎙️✨

A modern, universal, production-ready Flutter package for building real-time AI voice agents. Features fluid animated sound orbs, audio waveforms, WebSocket streaming, state management, and seamless interruption (barge-in).

Compatible with **any commercial backend** (Python/FastAPI, Node.js, WebSockets, OpenAI Realtime, ElevenLabs, LiveKit, or custom APIs).

---

## ✨ Features

- 🌟 **Fluid Glowing Sound Orb (`VoiceAgentOrb`)**: Multi-layered canvas shader animation reacting dynamically to audio decibels and states.
- 📊 **Live Audio Waveform (`VoiceWaveformVisualizer`)**: Dynamic sound bars visualizing audio frequency in real time.
- ⚡ **Turnkey UI (`VoiceAgentView` & `VoiceAgentSheet`)**: Complete drop-in screens and modal bottom sheets with state pills, live captions, and controls.
- 🔌 **Universal WebSocket Client (`VoiceAgentClient`)**: Handles authentication tokens, dynamic query parameters, initial handshake payloads, and ping heartbeats.
- 🛑 **Smart Interruption (Barge-in)**: Instantly halts AI speech playback when the user starts speaking.
- 🛠️ **Custom Protocol Adapter (`VoiceAgentProtocol`)**: Easily maps custom JSON schemas, message formats, and binary audio frames.

---

## 🚀 Installation

Add `flutter_voice_agent` to your `pubspec.yaml`:

```yaml
dependencies:
  flutter_voice_agent: ^0.0.1
```

Or install via terminal:

```bash
flutter pub add flutter_voice_agent
```

---

## 📖 Quick Start

### 1. Launch a Voice Session in 1 Line of Code

```dart
import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void openVoiceAgent(BuildContext context) {
  final client = VoiceAgentClient(
    config: VoiceAgentConfig(
      serverUrl: 'wss://api.example.com/voice-agent',
      token: 'YOUR_AUTH_TOKEN',
      metadata: {
        'userId': 'user_123',
        'conversationType': 'support',
      },
    ),
  );

  // Connect
  client.connect();

  // Show bottom sheet
  VoiceAgentSheet.show(
    context: context,
    controller: client,
    title: 'AI Companion',
  );
}
```

---

### 2. Standalone Glowing Voice Orb

Drop the `VoiceAgentOrb` into any custom screen:

```dart
VoiceAgentOrb(
  controller: voiceClient,
  size: 200,
  primaryColor: Colors.cyanAccent,
  secondaryColor: Colors.deepPurpleAccent,
  onTap: () {
    if (voiceClient.state == VoiceAgentState.speaking) {
      voiceClient.interrupt();
    }
  },
)
```

---

### 3. Headless Mode (Custom UI)

Listen to reactive streams directly:

```dart
final client = VoiceAgentClient(
  config: VoiceAgentConfig(
    serverUrl: 'wss://api.example.com/voice',
    tokenProvider: () async => await fetchFreshJwtToken(),
  ),
);

// Listen to state changes
client.stateStream.listen((state) {
  print('Voice state: ${state.displayLabel}');
});

// Listen to live transcripts
client.transcriptStream.listen((msg) {
  print('${msg.isUser ? "User" : "Agent"}: ${msg.text}');
});

// Listen to live audio decibels for visualizers
client.audioLevelStream.listen((level) {
  print('Audio Level (0.0 to 1.0): $level');
});

// Connect
await client.connect();
```

---

## ⚙️ Configuration (`VoiceAgentConfig`)

| Property | Type | Description |
| :--- | :--- | :--- |
| `serverUrl` | `String` | WebSocket endpoint (`wss://...`). |
| `token` | `String?` | Static API key or JWT token. |
| `tokenProvider` | `Future<String> Function()?` | Async callback to fetch or refresh short-lived tokens. |
| `headers` | `Map<String, String>?` | Custom HTTP headers sent during handshake. |
| `queryParameters` | `Map<String, dynamic>?` | Query parameters appended to URL. |
| `metadata` | `Map<String, dynamic>?` | Custom context parameters passed to backend. |
| `initialPayload` | `Map<String, dynamic>?` | JSON payload sent immediately when connection opens. |
| `audioConfig` | `AudioFormatConfig` | Audio specs (sampleRate: 16000, channels: 1, format: 'pcm16'). |
| `enableBargeIn` | `bool` | Automatically triggers interruption when user speaks. |

---

## 📄 License

MIT License. Free for commercial and open-source use.
