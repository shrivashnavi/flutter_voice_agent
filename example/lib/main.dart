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
      title: 'Action Agent Voice Demo',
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
  int _activeBackendIndex =
      0; // 0: Action Agent (Local Tools), 1: WebSocket, 2: Hugging Face

  final List<String> _createdNotes = [];
  final List<String> _calendarEvents = [];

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

  final bool _isSimulatorActive = true;
  Timer? _simulationTimer;

  List<VoiceAgentTool> get _deviceTools => [
    // 1. Create Note Action
    StandardDeviceTools.createNote(
      onSave: (title, content) async {
        setState(() => _createdNotes.add('$title: $content'));
        return 'Successfully saved note: "$title"';
      },
    ),

    // 2. Calendar Event Action
    StandardDeviceTools.calendarSchedule(
      onSchedule: (title, dateTime, duration) async {
        setState(
          () => _calendarEvents.add('$title at ${dateTime ?? "Tomorrow"}'),
        );
        return 'Added "$title" to your calendar for ${dateTime ?? "tomorrow"}.';
      },
    ),

    // 3. Phone Call Action (With Safety Confirmation)
    StandardDeviceTools.phoneCall(
      requiresConfirmation: true,
      onCall: (target, isPhone) async {
        return 'Connected phone call to $target';
      },
    ),

    // 4. Order Status Check Action
    StandardDeviceTools.checkOrderStatus(
      onCheck: (orderId) async {
        return 'Order #$orderId is Out for Delivery with estimated arrival today at 4:30 PM.';
      },
    ),
  ];

  @override
  void initState() {
    super.initState();
    _setupActionAgent();
    _startAudioSimulator();
  }

  void _setupActionAgent() {
    _client?.dispose();
    _client = VoiceAgentClient(
      config: VoiceAgentConfig(
        serverUrl: 'wss://echo.websocket.events',
        tools: _deviceTools,
        metadata: {'mode': 'agentic_tools'},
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
        tools: _deviceTools,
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
        tools: _deviceTools,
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

  void _triggerAgentAction(String actionPrompt) {
    if (_client == null) return;

    if (_activeBackendIndex == 2) {
      // Send directly to LLM with function calling
      _client!.sendText(actionPrompt);
    } else {
      // Simulate action execution locally
      if (actionPrompt.contains('note')) {
        _client!.handleToolCall(
          const VoiceAgentToolCall(
            id: 'call_note_1',
            name: 'create_note',
            arguments: {'title': 'Groceries', 'content': 'Milk, Bread, Butter'},
          ),
        );
      } else if (actionPrompt.contains('call')) {
        _client!.handleToolCall(
          const VoiceAgentToolCall(
            id: 'call_phone_1',
            name: 'make_phone_call',
            arguments: {'target': '+1 555-0199', 'is_phone_number': true},
          ),
        );
      } else if (actionPrompt.contains('calendar')) {
        _client!.handleToolCall(
          const VoiceAgentToolCall(
            id: 'call_cal_1',
            name: 'schedule_calendar_event',
            arguments: {
              'title': 'Dentist Checkup',
              'date_time': 'Tomorrow 10:00 AM',
            },
          ),
        );
      } else if (actionPrompt.contains('order')) {
        _client!.handleToolCall(
          const VoiceAgentToolCall(
            id: 'call_ord_1',
            name: 'check_order_status',
            arguments: {'order_id': 'ORD-8821'},
          ),
        );
      }
    }
  }

  void _launchTurnkeySheet() {
    if (_client == null) return;
    VoiceAgentSheet.show(
      context: context,
      controller: _client!,
      title: 'Action Agent Assistant',
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice Action Agent Demo'),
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
                ButtonSegment(value: 0, label: Text('🤖 Action Agent')),
                ButtonSegment(value: 1, label: Text('WebSocket')),
                ButtonSegment(value: 2, label: Text('🤗 Hugging Face')),
              ],
              selected: {_activeBackendIndex},
              onSelectionChanged: (val) {
                setState(() {
                  _activeBackendIndex = val.first;
                  if (_activeBackendIndex == 0) _setupActionAgent();
                  if (_activeBackendIndex == 1) _setupWebSocket();
                  if (_activeBackendIndex == 2) _setupHuggingFace();
                });
              },
            ),

            const SizedBox(height: 24),

            // Animated Glowing Orb
            if (client != null)
              Center(
                child: VoiceAgentOrb(
                  controller: client,
                  size: 200,
                  onTap: () {
                    if (client.state == VoiceAgentState.speaking) {
                      client.interrupt();
                    } else {
                      _triggerAgentAction('Create a grocery note');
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

            const SizedBox(height: 20),

            // Launch Full UI Button
            // UI Buttons: Full Sheet & Draggable Floating Bubble
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF06B6D4),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _launchTurnkeySheet,
                  icon: const Icon(Icons.mic, size: 20),
                  label: const Text(
                    'Open Full Sheet',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    if (VoiceAgentFloatingOverlay.isVisible) {
                      VoiceAgentFloatingOverlay.hide();
                    } else if (client != null) {
                      VoiceAgentFloatingOverlay.show(
                        context: context,
                        controller: client,
                      );
                    }
                    setState(() {});
                  },
                  icon: const Icon(
                    Icons.bubble_chart,
                    color: Colors.cyanAccent,
                    size: 20,
                  ),
                  label: Text(
                    VoiceAgentFloatingOverlay.isVisible
                        ? 'Hide Bubble'
                        : 'Floating Bubble',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),

            // Quick Agent Action Chips
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '⚡ Try Action Agent Commands:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: Colors.white70,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(
                    Icons.note_add,
                    size: 16,
                    color: Colors.cyanAccent,
                  ),
                  label: const Text('Create Grocery Note'),
                  onPressed: () =>
                      _triggerAgentAction('Create a note for milk and bread'),
                ),
                ActionChip(
                  avatar: const Icon(
                    Icons.phone,
                    size: 16,
                    color: Colors.greenAccent,
                  ),
                  label: const Text('Call +1 555-0199'),
                  onPressed: () =>
                      _triggerAgentAction('Make a phone call to +1 555-0199'),
                ),
                ActionChip(
                  avatar: const Icon(
                    Icons.calendar_today,
                    size: 16,
                    color: Colors.purpleAccent,
                  ),
                  label: const Text('Dentist Appointment'),
                  onPressed: () =>
                      _triggerAgentAction('Schedule dentist meeting tomorrow'),
                ),
                ActionChip(
                  avatar: const Icon(
                    Icons.local_shipping,
                    size: 16,
                    color: Colors.amberAccent,
                  ),
                  label: const Text('Check Order #8821'),
                  onPressed: () =>
                      _triggerAgentAction('Check status of order #8821'),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Active State Summary Cards
            if (_createdNotes.isNotEmpty || _calendarEvents.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '📋 Agent Execution Results:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    for (final note in _createdNotes)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '📝 Note: $note',
                          style: const TextStyle(
                            color: Colors.cyanAccent,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    for (final event in _calendarEvents)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '📅 Event: $event',
                          style: const TextStyle(
                            color: Colors.purpleAccent,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

            const SizedBox(height: 24),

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
                          'Hugging Face Action Agent',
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
                        labelText: 'Hugging Face Token (hf_...)',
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
                        labelText: 'Select Agent LLM',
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
                        'Apply Model',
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
            ],
          ],
        ),
      ),
    );
  }
}
