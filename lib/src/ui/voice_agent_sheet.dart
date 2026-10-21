import 'package:flutter/material.dart';

import '../core/voice_agent_client.dart';
import 'voice_agent_view.dart';

/// Modal bottom sheet utility for launching real-time Voice Agent sessions.
class VoiceAgentSheet {
  /// Displays a modal bottom sheet containing [VoiceAgentView].
  static Future<T?> show<T>({
    required BuildContext context,
    required VoiceAgentClient controller,
    String title = 'Voice Assistant',
    bool showTranscripts = true,
    BoxDecoration? backgroundDecoration,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.85,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: VoiceAgentView(
              controller: controller,
              title: title,
              showTranscripts: showTranscripts,
              backgroundDecoration: backgroundDecoration,
              onClose: () => Navigator.of(sheetContext).pop(),
            ),
          ),
        );
      },
    );
  }
}
