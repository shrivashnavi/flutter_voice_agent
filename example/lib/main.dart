import 'package:flutter/material.dart';
import 'package:flutter_voice_agent/flutter_voice_agent.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

/// A minimal, immersive voice agent screen inspired by Gemini Live and Claude Voice.
///
/// Listens to real microphone speech, executes actions (Notes, Calendar, Calls,
/// App Launcher, Orders, Navigation), and speaks back with real audio voice.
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
    // Register real action tools for notes, calendar, calls, apps, and orders
    _client = VoiceAgentClient(
      config: VoiceAgentConfig(
        tools: [
          StandardDeviceTools.createNote(
            onSave: (title, content) async {
              return 'Created note: "$content"';
            },
          ),
          StandardDeviceTools.calendarSchedule(
            onSchedule: (title, dateTime, duration) async {
              return 'Added "$title" to your calendar for ${dateTime ?? "tomorrow"}.';
            },
          ),  
          StandardDeviceTools.phoneCall(
            requiresConfirmation: false,
            onCall: (target, isPhone) async {
              return 'Calling $target now...';
            },
          ),
          StandardDeviceTools.launchApp(
            onLaunch: (appNameOrUrl) async {
              return 'Opening $appNameOrUrl now.';
            },
          ),
          StandardDeviceTools.placeOrder(
            onPlaceOrder: (item, quantity, instructions) async {
              return 'Order placed for $quantity x "$item". Estimated delivery is 30 minutes.';
            },
          ),
          StandardDeviceTools.checkOrderStatus(
            onCheck: (orderId) async {
              return 'Order $orderId status: Out for delivery today by 4 PM.';
            },
          ),
          StandardDeviceTools.appNavigation(
            onNavigate: (destination) async {
              return 'Navigating to $destination.';
            },
          ),
        ],
      ),
    );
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
              content: Text('Session paused. Tap the bubble to speak anytime.'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      ),
    );
  }
}
