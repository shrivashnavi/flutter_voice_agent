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
  VoiceAgentClient? _client;
  int _activeBackendIndex = 0; // 0: Simulator, 1: WebSocket, 2: Hugging Face

  // WebSocket Controllers
  final TextEditingController _wsUrlController = TextEditingController(
    text: 'wss://echo.websocket.events',
  );
  final TextEditingController _wsTokenController = TextEditingController(
    text: 'demo_token_123',
  );

  // Hugging Face Controllers
  final TextEditingController _hfTokenController = TextEditingController(
    text: '',
  );
  String _selectedHfModel = 'meta-llama/Meta-Llama-3-8B-Instruct';

  final List<String> _hfModels = [
    'meta-llama/Meta-Llama-3-8B-Instruct',
    'mistralai/Mistral-7B-Instruct-v0.3',
    'deepseek-ai/DeepSeek-R1-Distill-Qwen-8B',
    'google/gemma-2-9b-it',
    'Qwen/Qwen2.5-7B-Instruct',
  ];

  bool _isSimulatorActive = true;
  Timer? _simulationTimer;
  double _simulatedAudioLevel = 0.5;

  @override
  void initState() {
    super.initState();
    _setupSimulator();
    _startAudioSimulator();
  }

  void _setupSimulator() {
    _client?.dispose();
    _client = VoiceAgentClient(
      config: const VoiceAgentConfig(
        serverUrl: 'wss://echo.websocket.events',
        metadata: {'mode': 'simulator'},
      ),
    );
    setState(() {});
  }

  void _setupWebSocket() {
    _client?.dispose();
    _client = VoiceAgentClient(
      config: VoiceAgentConfig(
        serverUrl: _wsUrlController.text,
        token: _wsTokenController.text.isNotEmpty
            ? _wsTokenController.text
            : null,
      ),
    );
    _client?.connect();
    setState(() {});
  }

  void _setupHuggingFace() {
    _client?.dispose();
    _client = HuggingFaceVoiceClient(
      hfConfig: HuggingFaceConfig(
        apiKey: _hfTokenController.text,
        llmModel: _selectedHfModel,
      ),
    );
    _client?.connect();
    setState(() {});
  }

  void _startAudioSimulator() {
    _simulationTimer?.cancel();
    _simulationTimer = Timer.periodic(const Duration(milliseconds: 100), (
      timer,
    ) {
      if (_client != null &&
          _client!.state.isAudioActive &&
          _isSimulatorActive) {
        final rand = 0.2 + (0.8 * math.Random().nextDouble());
        _client!.updateAudioLevel(rand);
      }
    });
  }

  @override
  void dispose() {
    _simulationTimer?.cancel();
    _client?.dispose();
    _wsUrlController.dispose();
    _wsTokenController.dispose();
    _hfTokenController.dispose();
    super.dispose();
  }

  void _launchTurnkeySheet() {
    if (_client == null) return;
    VoiceAgentSheet.show(
      context: context,
      controller: _client!,
      title: _activeBackendIndex == 2 ? 'Hugging Face AI' : 'Voice Assistant',
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;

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
            // Backend Selector Tabs
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Simulator')),
                ButtonSegment(value: 1, label: Text('WebSocket')),
                ButtonSegment(value: 2, label: Text('🤗 Hugging Face')),
              ],
              selected: {_activeBackendIndex},
              onSelectionChanged: (val) {
                setState(() {
                  _activeBackendIndex = val.first;
                  if (_activeBackendIndex == 0) _setupSimulator();
                  if (_activeBackendIndex == 1) _setupWebSocket();
                  if (_activeBackendIndex == 2) _setupHuggingFace();
                });
              },
            ),

            const SizedBox(height: 28),

            // Animated Glowing Orb
            if (client != null)
              Center(
                child: VoiceAgentOrb(
                  controller: client,
                  size: 200,
                  onTap: () {
                    if (client.state == VoiceAgentState.speaking) {
                      client.interrupt();
                    } else if (_activeBackendIndex == 2) {
                      client.sendText('Hello! Who are you?');
                    } else {
                      client.updateAudioLevel(0.8);
                    }
                  },
                ),
              ),

            const SizedBox(height: 16),

            // Waveform Visualizer
            if (client != null)
              AnimatedBuilder(
                animation: client,
                builder: (context, _) => VoiceWaveformVisualizer(
                  audioLevel: client.currentAudioLevel,
                  isPlaying: true,
                  barCount: 7,
                  height: 36,
                  color: const Color(0xFF06B6D4),
                ),
              ),

            const SizedBox(height: 24),

            // Launch Full UI Button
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

            const SizedBox(height: 32),

            // Backend Settings Card
            if (_activeBackendIndex == 2) ...[
              // Hugging Face Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Text('🤗', style: TextStyle(fontSize: 22)),
                        SizedBox(width: 8),
                        Text(
                          'Hugging Face Model Configuration',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _hfTokenController,
                      decoration: InputDecoration(
                        labelText: 'Hugging Face User Access Token (hf_...)',
                        prefixIcon: const Icon(Icons.vpn_key),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedHfModel,
                      decoration: InputDecoration(
                        labelText: 'Select Open-Source LLM',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _hfModels.map((m) {
                        return DropdownMenuItem(
                          value: m,
                          child: Text(m, style: const TextStyle(fontSize: 13)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedHfModel = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber.shade700,
                      ),
                      onPressed: _setupHuggingFace,
                      icon: const Icon(Icons.check, color: Colors.white),
                      label: const Text(
                        'Apply & Connect Model',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_activeBackendIndex == 1) ...[
              // WebSocket Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Custom WebSocket Settings',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _wsUrlController,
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
                      controller: _wsTokenController,
                      decoration: InputDecoration(
                        labelText: 'Auth Token / Key',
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
                          child: OutlinedButton(
                            onPressed: _setupWebSocket,
                            child: const Text('Connect Live'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => client?.disconnect(),
                            child: const Text('Disconnect'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Simulator Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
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
                          client?.updateAudioLevel(val);
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
