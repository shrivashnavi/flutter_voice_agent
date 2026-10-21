import 'dart:async';
import 'dart:math' as math;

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
      title: 'Flutter Voice Agent Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF090D16),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF06B6D4),
          secondary: Color(0xFF8B5CF6),
        ),
      ),
      home: const DemoHomeScreen(),
    );
  }
}

class DemoHomeScreen extends StatefulWidget {
  const DemoHomeScreen({super.key});

  @override
  State<DemoHomeScreen> createState() => _DemoHomeScreenState();
}

class _DemoHomeScreenState extends State<DemoHomeScreen> {
  late final VoiceAgentClient _client;
  final TextEditingController _urlController = TextEditingController(
    text: 'wss://echo.websocket.events',
  );
  final TextEditingController _tokenController = TextEditingController(
    text: 'demo_token_123',
  );

  bool _isSimulatorActive = true;
  Timer? _simulationTimer;
  double _simulatedAudioLevel = 0.5;

  @override
  void initState() {
    super.initState();
    _initializeClient();
    _startAudioSimulator();
  }

  void _initializeClient() {
    _client = VoiceAgentClient(
      config: VoiceAgentConfig(
        serverUrl: _urlController.text,
        token: _tokenController.text,
        metadata: const {'app': 'voice_agent_demo', 'environment': 'sandbox'},
      ),
    );
  }

  void _startAudioSimulator() {
    _simulationTimer?.cancel();
    _simulationTimer = Timer.periodic(const Duration(milliseconds: 100), (
      timer,
    ) {
      if (!_isSimulatorActive) return;
      if (_client.state.isAudioActive) {
        final rand = 0.2 + (0.8 * math.Random().nextDouble());
        _client.updateAudioLevel(rand);
      }
    });
  }

  @override
  void dispose() {
    _simulationTimer?.cancel();
    _client.dispose();
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _simulateVoiceCycle() {
    // Cycles through: listening -> thinking -> speaking -> idle
    setState(() => _isSimulatorActive = true);
    _client.updateAudioLevel(0.85);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Simulating conversational voice turn...'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _launchTurnkeySheet() {
    VoiceAgentSheet.show(
      context: context,
      controller: _client,
      title: 'AI Companion',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Flutter Voice Agent Demo'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Interactive Glowing Orb Preview
            const SizedBox(height: 12),
            Center(
              child: VoiceAgentOrb(
                controller: _client,
                size: 200,
                onTap: () {
                  if (_client.state == VoiceAgentState.speaking) {
                    _client.interrupt();
                  } else {
                    _simulateVoiceCycle();
                  }
                },
              ),
            ),
            const SizedBox(height: 16),

            // Waveform Visualizer
            AnimatedBuilder(
              animation: _client,
              builder: (context, _) => VoiceWaveformVisualizer(
                audioLevel: _client.currentAudioLevel,
                isPlaying: true,
                barCount: 7,
                height: 36,
                color: const Color(0xFF06B6D4),
              ),
            ),

            const SizedBox(height: 28),

            // Launch Full Turnkey UI Button
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF06B6D4),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _launchTurnkeySheet,
              icon: const Icon(Icons.mic, size: 22),
              label: const Text(
                'Open Voice Agent Sheet',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),

            const SizedBox(height: 36),

            // Backend Connection Settings Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Backend Connection Settings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _urlController,
                    decoration: InputDecoration(
                      labelText: 'WebSocket URL',
                      prefixIcon: const Icon(Icons.link),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tokenController,
                    decoration: InputDecoration(
                      labelText: 'Auth Token / API Key',
                      prefixIcon: const Icon(Icons.key),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _initializeClient();
                            _client.connect();
                          },
                          icon: const Icon(Icons.power),
                          label: const Text('Connect Live'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _client.disconnect(),
                          icon: const Icon(Icons.power_off),
                          label: const Text('Disconnect'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Audio Level Slider for testing animations
            Text(
              'Simulated Audio Decibel: ${(_simulatedAudioLevel * 100).toInt()}%',
              style: const TextStyle(color: Colors.white70),
            ),
            Slider(
              value: _simulatedAudioLevel,
              min: 0.0,
              max: 1.0,
              onChanged: (val) {
                setState(() {
                  _simulatedAudioLevel = val;
                  _isSimulatorActive = false;
                  _client.updateAudioLevel(val);
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
