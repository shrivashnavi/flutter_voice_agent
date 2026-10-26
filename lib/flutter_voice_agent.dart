/// A universal, modern Flutter package for building real-time AI voice agents
/// with function calling, action execution, and streaming audio.
library;

// Agentic Function Calling & Tools
export 'src/agent/standard_device_tools.dart';
export 'src/agent/voice_agent_intent_engine.dart';
export 'src/agent/voice_agent_tool.dart';

// Core Models and Client
export 'src/core/voice_agent_client.dart';
export 'src/core/voice_agent_config.dart';
export 'src/core/voice_agent_message.dart';
export 'src/core/voice_agent_state.dart';

// Protocols
export 'src/protocol/default_json_protocol.dart';
export 'src/protocol/elevenlabs_protocol.dart';
export 'src/protocol/gemini_live_protocol.dart';
export 'src/protocol/openai_realtime_protocol.dart';
export 'src/protocol/voice_agent_protocol.dart';

// Hugging Face Integration
export 'src/providers/hugging_face/hugging_face_config.dart';
export 'src/providers/hugging_face/hugging_face_voice_client.dart';

// UI Components
export 'src/ui/voice_agent_orb.dart';
export 'src/ui/voice_agent_overlay.dart';
export 'src/ui/voice_agent_sheet.dart';
export 'src/ui/voice_agent_view.dart';
export 'src/ui/voice_waveform.dart';
