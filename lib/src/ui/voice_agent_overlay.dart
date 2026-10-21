import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import 'voice_agent_orb.dart';
import 'voice_agent_sheet.dart';

/// A global, draggable floating voice agent bubble (like Siri or Messenger chat heads)
/// that hovers on top of any screen in the application.
class VoiceAgentFloatingOverlay {
  static OverlayEntry? _activeEntry;

  /// Attaches a global draggable floating voice bubble to the screen.
  static void show({
    required BuildContext context,
    required VoiceAgentClient controller,
    double initialX = 20,
    double initialY = 120,
    VoidCallback? onDismiss,
  }) {
    if (_activeEntry != null) return;

    final overlay = Overlay.of(context);
    _activeEntry = OverlayEntry(
      builder: (ctx) => _DraggableFloatingBubble(
        controller: controller,
        initialX: initialX,
        initialY: initialY,
        onDismiss: () {
          hide();
          onDismiss?.call();
        },
      ),
    );

    overlay.insert(_activeEntry!);
  }

  /// Removes the floating bubble from the screen.
  static void hide() {
    _activeEntry?.remove();
    _activeEntry = null;
  }

  /// Whether the floating overlay is currently visible.
  static bool get isVisible => _activeEntry != null;
}

class _DraggableFloatingBubble extends StatefulWidget {
  final VoiceAgentClient controller;
  final double initialX;
  final double initialY;
  final VoidCallback onDismiss;

  const _DraggableFloatingBubble({
    required this.controller,
    required this.initialX,
    required this.initialY,
    required this.onDismiss,
  });

  @override
  State<_DraggableFloatingBubble> createState() =>
      _DraggableFloatingBubbleState();
}

class _DraggableFloatingBubbleState extends State<_DraggableFloatingBubble> {
  late double _x;
  late double _y;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _x = widget.initialX;
    _y = widget.initialY;
  }

  void _snapToNearestEdge(Size screenSize) {
    const bubbleSize = 64.0;
    const padding = 16.0;

    final midX = screenSize.width / 2;
    setState(() {
      _x = _x < midX ? padding : screenSize.width - bubbleSize - padding;
      _y =
          _y.clamp(padding + 40, screenSize.height - bubbleSize - padding - 40);
      _isDragging = false;
    });
  }

  void _expandToFullSheet(BuildContext context) {
    VoiceAgentSheet.show(
      context: context,
      controller: widget.controller,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return Positioned(
      left: _x,
      top: _y,
      child: GestureDetector(
        onPanStart: (_) => setState(() => _isDragging = true),
        onPanUpdate: (details) {
          setState(() {
            _x += details.delta.dx;
            _y += details.delta.dy;
          });
        },
        onPanEnd: (_) => _snapToNearestEdge(screenSize),
        onTap: () => _expandToFullSheet(context),
        child: AnimatedScale(
          scale: _isDragging ? 1.15 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.cyanAccent.withValues(alpha: 0.35),
                    blurRadius: 18,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VoiceAgentOrb(
                    controller: widget.controller,
                    size: 64,
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: widget.onDismiss,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            size: 12, color: Colors.white70),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
