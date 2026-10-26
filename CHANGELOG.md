## 0.1.0

First public release.

* Three modes with one API: standalone (on-device intent engine), Hugging Face (`HuggingFaceVoiceClient`), and WebSocket backends.
* Wire protocols for OpenAI Realtime (`OpenAIRealtimeProtocol`), Gemini Live (`GeminiLiveProtocol`), and ElevenLabs Agents (`ElevenLabsProtocol`). The `VoiceAgentConfig.openAI`, `.gemini`, and `.elevenLabs` presets select them automatically.
* Tool calling with `VoiceAgentTool` and `StandardDeviceTools` (notes, calendar, calls, orders, order status, app launch, navigation).
* Confirmation for sensitive tools in every mode, answered by voice ("yes"/"no") or from the UI. `phoneCall` and `placeOrder` confirm by default.
* WebSocket handshake headers are sent on native platforms. Query parameters, which can hold API keys, are kept out of logs.
* Hugging Face mode uses the Inference Providers router for chat and the device voice for replies by default.
* UI: `VoiceAgentView`, `VoiceAgentSheet`, `VoiceAgentFloatingOverlay`, `VoiceAgentOrb`, `VoiceWaveformVisualizer`.
