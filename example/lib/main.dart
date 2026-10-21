import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
  runApp(const VoiceAgentExampleApp());
}

class VoiceAgentExampleApp extends StatelessWidget {
  const VoiceAgentExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice Agent',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF030712),
      ),
      home: const GeminiClaudeVoiceScreen(),
    );
  }
}

/// A minimal, immersive voice agent screen just like Gemini Live and Claude Voice.
///
/// Features just the centered breathing fluid bubble, subtle typography, and minimal glass controls.
class GeminiClaudeVoiceScreen extends StatefulWidget {
  const GeminiClaudeVoiceScreen({super.key});

  @override
  State<GeminiClaudeVoiceScreen> createState() =>
      _GeminiClaudeVoiceScreenState();
}

class _GeminiClaudeVoiceScreenState extends State<GeminiClaudeVoiceScreen> {
  late final VoiceAgentClient _client;

  @override
  void initState() {
    super.initState();
    // Zero-config out-of-the-box: if no URL is given, acts as a voice agent directly!
    _client = VoiceAgentClient();
    _client.connect();
  }

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: VoiceAgentView(
        controller: _client,
        title: 'Voice Agent',
        showTranscripts: true,
        onClose: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Session ended. Tap the bubble to speak again.'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      ),
    );
  }
}
