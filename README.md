# Flutter Voice Agent 🎙️🤖

A modern, production-grade Flutter package for building real-time AI **Voice Action Agents**. Go beyond simple chat: build agents that take real-world actions on device—open apps, take notes, schedule calendar events, make phone calls, and place or check orders.

Compatible with **any backend**: Hugging Face (Llama 3, Whisper, Mistral), OpenAI Realtime, ElevenLabs, LiveKit, FastAPI, or custom WebSockets.

---

## ✨ Features

- 🤖 **Action Agent & Tool Calling (`VoiceAgentTool`)**: Empower your voice agent to execute real functions (notes, calendar, phone calls, navigation, e-commerce orders).
- 🛡️ **Built-in Safety Confirmation**: Sensitive actions (payments, phone calls) trigger interactive in-UI user authorization cards before executing.
- 📱 **Standard Device Tools (`StandardDeviceTools`)**: Pre-configured tools for Notes, Calendar, Phone calls, Order tracking, and App launching.
- 🌟 **Fluid Glowing Sound Orb (`VoiceAgentOrb`)**: Multi-layered canvas shader animation reacting dynamically to audio decibels and states (Siri & ChatGPT style).
- 📊 **Live Audio Waveform (`VoiceWaveformVisualizer`)**: Dynamic sound bars visualizing audio frequency in real time.
- ⚡ **Turnkey UI (`VoiceAgentView` & `VoiceAgentSheet`)**: Complete drop-in screens with state badges, live captions, action execution notifications, and controls.
- 🤗 **Native Hugging Face Integration (`HuggingFaceVoiceClient`)**: Run any open-source model directly with your Hugging Face API key without needing a custom WebSocket server.
- 🛑 **Smart Interruption (Barge-in)**: Instantly halts AI speech playback when the user starts speaking.

---

## 🚀 Quick Start: Building a True Action Agent

### 1. Register Action Tools & Launch Agent

```dart
import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void startVoiceAgent(BuildContext context) {
  final client = VoiceAgentClient(
    config: VoiceAgentConfig(
      serverUrl: 'wss://api.example.com/voice-agent',
      tools: [
        // 1. Create Note Action
        StandardDeviceTools.createNote(
          onSave: (title, content) async {
            await myNoteService.save(title, content);
            return 'Note "$title" saved successfully!';
          },
        ),

        // 2. Schedule Calendar Event
        StandardDeviceTools.calendarSchedule(
          onSchedule: (title, dateTime, duration) async {
            await myCalendarService.addEvent(title, dateTime);
            return 'Event scheduled for $dateTime.';
          },
        ),

        // 3. Make Phone Call (Requires user confirmation card)
        StandardDeviceTools.phoneCall(
          requiresConfirmation: true,
          onCall: (target, isPhone) async {
            await myPhoneService.call(target);
            return 'Calling $target...';
          },
        ),

        // 4. Custom App Action: Place Order
        VoiceAgentTool(
          name: 'place_order',
          description: 'Places an order for an item in the store.',
          parameters: {
            'type': 'object',
            'properties': {
              'item': {'type': 'string', 'description': 'The product to order'},
              'quantity': {'type': 'integer', 'description': 'Number of items'},
            },
            'required': ['item'],
          },
          handler: (args) async {
            final orderId = await shopService.order(args['item'], args['quantity'] ?? 1);
            return 'Order placed! Order ID is #$orderId.';
          },
        ),
      ],
    ),
  );

  client.connect();

  // Launch the turnkey voice UI sheet!
  VoiceAgentSheet.show(
    context: context,
    controller: client,
    title: 'Personal AI Assistant',
  );
}
```

---

### 2. Zero-Backend Hugging Face Agent

Pass your registered tools directly into `HuggingFaceVoiceClient`:

```dart
final client = HuggingFaceVoiceClient(
  hfConfig: HuggingFaceConfig(
    apiKey: 'hf_YOUR_TOKEN',
    llmModel: 'meta-llama/Meta-Llama-3-8B-Instruct',
    tools: [
      StandardDeviceTools.createNote(onSave: (title, content) async => 'Saved!'),
      StandardDeviceTools.checkOrderStatus(onCheck: (id) async => 'Delivered!'),
    ],
  ),
);

await client.connect();
```

---

## 📱 Platform Permissions

Add the required audio and network permissions to your project:

### Android (`android/app/src/main/AndroidManifest.xml`)
```xml
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

### iOS (`ios/Runner/Info.plist`)
```xml
<key>NSMicrophoneUsageDescription</key>
<string>Microphone access is needed for conversational voice agent interactions.</string>
```

---

## 📄 License

MIT License. Free for commercial and open-source use.
