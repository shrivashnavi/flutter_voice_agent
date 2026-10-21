/// A universal, modern Flutter package for building real-time AI voice agent interfaces
/// and streaming audio over WebSockets or Hugging Face open-source models.
library;

// Core Models and Client
export 'src/core/voice_agent_client.dart';
export 'src/core/voice_agent_config.dart';
export 'src/core/voice_agent_message.dart';
export 'src/core/voice_agent_state.dart';

// Protocols
export 'src/protocol/default_json_protocol.dart';
export 'src/protocol/voice_agent_protocol.dart';

// Hugging Face Integration
export 'src/providers/hugging_face/hugging_face_config.dart';
export 'src/providers/hugging_face/hugging_face_voice_client.dart';

// UI Components
export 'src/ui/voice_agent_orb.dart';
export 'src/ui/voice_agent_sheet.dart';
export 'src/ui/voice_agent_view.dart';
export 'src/ui/voice_waveform.dart';
