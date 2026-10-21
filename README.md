# Flutter Voice Agent 🎙️✨

A modern, universal, production-ready Flutter package for building real-time AI voice agents. Features fluid animated sound orbs, audio waveforms, WebSocket streaming, state management, and direct integration with **Hugging Face open-source AI models** (Llama 3, Whisper, Mistral, DeepSeek, Gemma).

Compatible with **any backend**: Hugging Face, LiveKit, OpenAI Realtime, ElevenLabs, FastAPI, Node.js, or custom WebSockets.

---

## ✨ Features

- 🌟 **Fluid Glowing Sound Orb (`VoiceAgentOrb`)**: Multi-layered canvas shader animation reacting dynamically to audio decibels and states (Siri & ChatGPT style).
- 📊 **Live Audio Waveform (`VoiceWaveformVisualizer`)**: Dynamic sound bars visualizing audio frequency in real time.
- ⚡ **Turnkey UI (`VoiceAgentView` & `VoiceAgentSheet`)**: Complete drop-in screens and modal bottom sheets with state pills, live captions, and controls.
- 🤗 **Native Hugging Face Integration (`HuggingFaceVoiceClient`)**: Run any open-source model directly with your Hugging Face API key without needing a custom WebSocket backend!
- 🌐 **Hugging Face Spaces (`VoiceAgentConfig.huggingFaceSpace`)**: 1-line connection to any real-time Voice Agent Space hosted on Hugging Face.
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

---

## 📖 Quick Start

### 1. Using Hugging Face Models Directly (Zero-Backend Setup)

Connect directly to **Llama 3, Whisper, Mistral, or DeepSeek** with just your Hugging Face token:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void openHuggingFaceVoiceAgent(BuildContext context) {
  final client = HuggingFaceVoiceClient(
    hfConfig: const HuggingFaceConfig(
      apiKey: 'hf_YOUR_USER_ACCESS_TOKEN',
      llmModel: 'meta-llama/Meta-Llama-3-8B-Instruct',
      sttModel: 'openai/whisper-large-v3-turbo',
      ttsModel: 'facebook/mms-tts-eng',
      systemPrompt: 'You are a friendly, witty AI companion. Answer concisely.',
    ),
  );

  client.connect();

  // Launch modal voice UI
  VoiceAgentSheet.show(
    context: context,
    controller: client,
    title: 'Hugging Face Voice Assistant',
  );
}
```

---

### 2. Using a Hugging Face Space (Real-time WebSockets)

```dart
final client = VoiceAgentClient(
  config: VoiceAgentConfig.huggingFaceSpace(
    spaceName: 'username/my-voice-space',
    hfToken: 'hf_YOUR_TOKEN',
  ),
);

await client.connect();
```

---

### 3. Using with Any Custom WebSocket / Commercial Backend

```dart
final client = VoiceAgentClient(
  config: VoiceAgentConfig(
    serverUrl: 'wss://api.mybackend.com/voice-agent',
    token: 'USER_AUTH_TOKEN',
    metadata: {
      'userId': 'user_882',
      'conversationMode': 'customer_support',
    },
  ),
);

await client.connect();
```

---

### 4. Standalone Glowing Voice Orb

Drop the `VoiceAgentOrb` into any screen:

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

## ⚙️ Configuration Reference

### `HuggingFaceConfig`
| Property | Default | Description |
| :--- | :--- | :--- |
| `apiKey` | *(Required)* | Your Hugging Face user access token (`hf_...`). |
| `llmModel` | `meta-llama/Meta-Llama-3-8B-Instruct` | Conversation model (Llama 3, Mistral, Gemma, DeepSeek). |
| `sttModel` | `openai/whisper-large-v3-turbo` | Speech-to-Text model. |
| `ttsModel` | `facebook/mms-tts-eng` | Text-to-Speech model. |
| `systemPrompt` | Default assistant prompt | Persona instructions for the AI model. |
| `customEndpointUrl` | `null` | Optional dedicated private Hugging Face Inference Endpoint. |

### `VoiceAgentConfig`
| Property | Type | Description |
| :--- | :--- | :--- |
| `serverUrl` | `String` | WebSocket endpoint (`wss://...`). |
| `token` | `String?` | Static API key or JWT token. |
| `tokenProvider` | `Future<String> Function()?` | Async callback to fetch or refresh short-lived tokens. |
| `headers` | `Map<String, String>?` | Custom HTTP headers sent during handshake. |
| `queryParameters` | `Map<String, dynamic>?` | Query parameters appended to URL. |
| `metadata` | `Map<String, dynamic>?` | Custom context parameters passed to backend. |
| `enableBargeIn` | `bool` | Automatically triggers interruption when user speaks. |

---

## 📄 License

MIT License. Free for commercial and open-source use.
