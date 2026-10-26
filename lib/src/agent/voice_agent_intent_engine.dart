import 'dart:math' as math;
import 'voice_agent_tool.dart';

/// The resolved intent from a user's spoken voice command.
class VoiceAgentIntentResult {
  /// Tool call to execute, if user query mapped to an action tool.
  final VoiceAgentToolCall? toolCall;

  /// Direct assistant reply, if query was conversational, time, math, or assistance.
  final String? directReply;

  /// True if user's response was answering a confirmation prompt (yes/no).
  final bool isConfirmation;

  /// True for 'yes/confirm', false for 'no/cancel'.
  final bool? confirmationValue;

  const VoiceAgentIntentResult.tool(this.toolCall)
      : directReply = null,
        isConfirmation = false,
        confirmationValue = null;

  const VoiceAgentIntentResult.reply(this.directReply)
      : toolCall = null,
        isConfirmation = false,
        confirmationValue = null;

  const VoiceAgentIntentResult.confirmation(this.confirmationValue)
      : toolCall = null,
        directReply = null,
        isConfirmation = true;

  bool get hasToolCall => toolCall != null;
  bool get hasReply => directReply != null && directReply!.isNotEmpty;
}

/// Robust on-device intent and entity parsing engine.
///
/// Intelligently translates spoken voice into concrete action executions:
/// Notes, Calendar, Calls, App Launching, Orders, Calculations, and Clock queries.
class VoiceAgentIntentEngine {
  /// Resolves the user's spoken query into an actionable tool call or response.
  static VoiceAgentIntentResult resolveIntent({
    required String userQuery,
    required Map<String, VoiceAgentTool> availableTools,
    VoiceAgentToolCall? pendingConfirmation,
  }) {
    final trimmed = userQuery.trim();
    if (trimmed.isEmpty) {
      return const VoiceAgentIntentResult.reply(
          'I am listening. What can I do for you?');
    }

    final lower = trimmed.toLowerCase();

    // 1. Check for Pending Confirmation (Yes / No / Confirm / Cancel)
    if (pendingConfirmation != null) {
      final clean = lower.replaceAll(RegExp(r'[^\w\s]'), '');
      if (RegExp(
              r'\b(yes|yeah|yep|sure|confirm|proceed|go ahead|do it|ok|okay|yup)\b')
          .hasMatch(clean)) {
        return const VoiceAgentIntentResult.confirmation(true);
      }
      if (RegExp(r'\b(no|nope|cancel|stop|dont|abort|dismiss|negative)\b')
          .hasMatch(clean)) {
        return const VoiceAgentIntentResult.confirmation(false);
      }
    }

    // 2. Math & Arithmetic Calculations
    final mathResult = _evaluateMath(lower);
    if (mathResult != null) {
      return VoiceAgentIntentResult.reply(mathResult);
    }

    // 3. Current Time & Date
    final clockResult = _checkClockAndDate(lower);
    if (clockResult != null) {
      return VoiceAgentIntentResult.reply(clockResult);
    }

    // 4. Action Tool Matching & Entity Extraction

    // A. Open Application / App Launching ("open calendar", "open whatsapp", "open youtube", "open camera")
    if (availableTools.containsKey('open_application')) {
      final openMatch = _matchOpenApp(trimmed);
      if (openMatch != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'open_application',
            arguments: {'target': openMatch},
          ),
        );
      }
    }

    // B. Notes & Memos ("create note", "take notes", "make a note", "note down", "remember to")
    if (availableTools.containsKey('create_note')) {
      final noteArgs = _matchCreateNote(trimmed);
      if (noteArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'create_note',
            arguments: noteArgs,
          ),
        );
      }
    }

    // C. Calendar & Meetings ("schedule meeting tomorrow at 3 pm", "calendar event")
    if (availableTools.containsKey('schedule_calendar_event')) {
      final calendarArgs = _matchCalendar(trimmed);
      if (calendarArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'schedule_calendar_event',
            arguments: calendarArgs,
          ),
        );
      }
    }

    // D. Phone Calls ("call Mom", "dial 9876543210", "call Dr. Sarah")
    if (availableTools.containsKey('make_phone_call')) {
      final callArgs = _matchPhoneCall(trimmed);
      if (callArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'make_phone_call',
            arguments: callArgs,
          ),
        );
      }
    }

    // E. Place Orders ("order 2 pizzas", "place order for medicine", "buy coffee")
    if (availableTools.containsKey('place_order')) {
      final orderArgs = _matchPlaceOrder(trimmed);
      if (orderArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'place_order',
            arguments: orderArgs,
          ),
        );
      }
    }

    // F. Check Order Status ("track order", "check order ORD-99", "where is my order")
    if (availableTools.containsKey('check_order_status')) {
      final trackArgs = _matchCheckOrder(trimmed);
      if (trackArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'check_order_status',
            arguments: trackArgs,
          ),
        );
      }
    }

    // G. App Navigation ("go to settings", "navigate to profile", "open cart")
    if (availableTools.containsKey('navigate_to_screen')) {
      final navArgs = _matchNavigation(trimmed);
      if (navArgs != null) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: 'navigate_to_screen',
            arguments: navArgs,
          ),
        );
      }
    }

    // H. Custom Registered Tools (dynamic fallback)
    for (final tool in availableTools.values) {
      final toolNameSpaced = tool.name.replaceAll('_', ' ').toLowerCase();
      if (lower.contains(toolNameSpaced)) {
        return VoiceAgentIntentResult.tool(
          VoiceAgentToolCall(
            id: _generateId(),
            name: tool.name,
            arguments: {'query': trimmed},
          ),
        );
      }
    }

    // 5. Assistant Identity, Capabilities, and Social Small Talk
    final socialResult = _handleConversational(lower, trimmed);
    return VoiceAgentIntentResult.reply(socialResult);
  }

  // --- Entity Extractors ---

  static String? _matchOpenApp(String query) {
    final regex = RegExp(
      r'^(?:please\s+)?(?:can you\s+)?(?:open|launch|start)\s+(?:the\s+)?([a-zA-Z0-9\s]+?)(?:\s+app)?(?:\s+for me)?$',
      caseSensitive: false,
    );
    final match = regex.firstMatch(query);
    if (match != null) {
      final appName = match.group(1)?.trim();
      if (appName != null && appName.isNotEmpty) {
        return _capitalize(appName);
      }
    }
    return null;
  }

  static Map<String, dynamic>? _matchCreateNote(String query) {
    final lower = query.toLowerCase();

    // Regex patterns for notes
    final patterns = [
      RegExp(
          r'^(?:please\s+)?(?:can you\s+)?(?:create|make|take|write|save|add)\s+(?:a\s+)?\b(?:notes|note|memo)\b\s*(?:to|that|about|for|saying|:)?\s*(.*)$',
          caseSensitive: false),
      RegExp(r'^(?:please\s+)?note down\s*(.*)$', caseSensitive: false),
      RegExp(r'^(?:please\s+)?remember to\s*(.*)$', caseSensitive: false),
      RegExp(r'^(?:please\s+)?remember that\s*(.*)$', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(query);
      if (match != null) {
        String content = match.group(1)?.trim() ?? '';
        if (content.isEmpty) content = query;

        // Generate clean title
        final words = content.split(' ');
        final titleWords = words.take(math.min(4, words.length)).join(' ');
        final title = _capitalize(titleWords);

        return {
          'title': title.isNotEmpty ? title : 'Note',
          'content': content,
        };
      }
    }

    if (lower.startsWith('note') || lower.contains('create note')) {
      return {
        'title': 'Quick Note',
        'content': query,
      };
    }

    return null;
  }

  static Map<String, dynamic>? _matchCalendar(String query) {
    final lower = query.toLowerCase();
    final isCalendarIntent = lower.contains('schedule') ||
        lower.contains('meeting') ||
        lower.contains('appointment') ||
        lower.contains('calendar') ||
        lower.contains('remind me');

    if (!isCalendarIntent) return null;

    // Extract Date/Time expressions
    final timeRegex = RegExp(
      r'\b(tomorrow(?:\s+at\s+\d+(?::\d+)?\s*(?:am|pm)?)?|today(?:\s+at\s+\d+(?::\d+)?\s*(?:am|pm)?)?|at\s+\d+(?::\d+)?\s*(?:am|pm)?|on\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)(?:\s+at\s+\d+(?::\d+)?\s*(?:am|pm)?)?|next\s+week)\b',
      caseSensitive: false,
    );

    final timeMatch = timeRegex.firstMatch(query);
    final dateTime = timeMatch?.group(0)?.trim() ?? 'Tomorrow';

    // Extract Event Title
    String title = query;
    if (timeMatch != null) {
      title = title.replaceRange(timeMatch.start, timeMatch.end, '').trim();
    }
    title = title
        .replaceAll(
            RegExp(
                r'^(?:please\s+)?(?:can you\s+)?(?:schedule|add to calendar|set a meeting|book appointment|remind me to)\s*',
                caseSensitive: false),
            '')
        .trim();

    if (title.isEmpty) title = 'Scheduled Event';
    return {
      'title': _capitalize(title),
      'date_time': dateTime,
      'duration': '30 minutes',
    };
  }

  static Map<String, dynamic>? _matchPhoneCall(String query) {
    final regex = RegExp(
      r'^(?:please\s+)?(?:can you\s+)?(?:call|dial|phone|make a call to|place a call to)\s+(.+)$',
      caseSensitive: false,
    );
    final match = regex.firstMatch(query);
    if (match != null) {
      final target = match.group(1)?.trim() ?? '';
      final isPhone = RegExp(r'^\+?[0-9\s\-()]+$').hasMatch(target);
      return {
        'target': _capitalize(target),
        'is_phone_number': isPhone,
      };
    }
    return null;
  }

  static Map<String, dynamic>? _matchPlaceOrder(String query) {
    final regex = RegExp(
      r'^(?:please\s+)?(?:can you\s+)?(?:place (?:an\s+)?order for|order|buy|purchase)\s+(.+)$',
      caseSensitive: false,
    );
    final match = regex.firstMatch(query);
    if (match != null) {
      final raw = match.group(1)?.trim() ?? '';

      int quantity = 1;
      String item = raw;

      // Check for numeric or word quantity at start
      final qtyRegex = RegExp(r'^(\d+|one|two|three|four|five)\s+(.+)$',
          caseSensitive: false);
      final qtyMatch = qtyRegex.firstMatch(raw);
      if (qtyMatch != null) {
        final qStr = qtyMatch.group(1)!.toLowerCase();
        quantity = switch (qStr) {
          'one' => 1,
          'two' => 2,
          'three' => 3,
          'four' => 4,
          'five' => 5,
          _ => int.tryParse(qStr) ?? 1,
        };
        item = qtyMatch.group(2)!.trim();
      }

      return {
        'item': _capitalize(item),
        'quantity': quantity,
      };
    }
    return null;
  }

  static Map<String, dynamic>? _matchCheckOrder(String query) {
    final lower = query.toLowerCase();
    final isOrderCheck = lower.contains('order') || lower.contains('track');
    if (!isOrderCheck) return null;

    final idRegex = RegExp(r'\b([A-Z0-9\-_]{4,})\b');
    final match = idRegex.firstMatch(query);
    final orderId = match?.group(1) ?? 'ORD-1092';

    return {
      'order_id': orderId,
    };
  }

  static Map<String, dynamic>? _matchNavigation(String query) {
    final regex = RegExp(
      r'^(?:please\s+)?(?:can you\s+)?(?:go to|navigate to|take me to|show (?:my\s+)?)\s+([a-zA-Z0-9\s]+?)$',
      caseSensitive: false,
    );
    final match = regex.firstMatch(query);
    if (match != null) {
      final destination = match.group(1)?.trim() ?? 'home';
      return {
        'destination': destination.toLowerCase(),
      };
    }
    return null;
  }

  // --- Computations & Conversational ---

  static String? _evaluateMath(String query) {
    // Addition
    final addMatch = RegExp(
            r'(?:what is|calculate)?\s*(\d+(?:\.\d+)?)\s*(?:\+|\bplus\b|\band\b)\s*(\d+(?:\.\d+)?)')
        .firstMatch(query);
    if (addMatch != null) {
      final a = double.parse(addMatch.group(1)!);
      final b = double.parse(addMatch.group(2)!);
      final res = a + b;
      return '$a plus $b is ${_formatNum(res)}.';
    }

    // Subtraction
    final subMatch = RegExp(
            r'(?:what is|calculate)?\s*(\d+(?:\.\d+)?)\s*(?:-|\bminus\b|\btake away\b)\s*(\d+(?:\.\d+)?)')
        .firstMatch(query);
    if (subMatch != null) {
      final a = double.parse(subMatch.group(1)!);
      final b = double.parse(subMatch.group(2)!);
      final res = a - b;
      return '$a minus $b is ${_formatNum(res)}.';
    }

    // Multiplication
    final mulMatch = RegExp(
            r'(?:what is|calculate)?\s*(\d+(?:\.\d+)?)\s*(?:\*|x|\btimes\b|\bmultiplied by\b)\s*(\d+(?:\.\d+)?)')
        .firstMatch(query);
    if (mulMatch != null) {
      final a = double.parse(mulMatch.group(1)!);
      final b = double.parse(mulMatch.group(2)!);
      final res = a * b;
      return '$a times $b is ${_formatNum(res)}.';
    }

    // Division
    final divMatch = RegExp(
            r'(?:what is|calculate)?\s*(\d+(?:\.\d+)?)\s*(?:\/|\bdivided by\b|\bover\b)\s*(\d+(?:\.\d+)?)')
        .firstMatch(query);
    if (divMatch != null) {
      final a = double.parse(divMatch.group(1)!);
      final b = double.parse(divMatch.group(2)!);
      if (b == 0) return 'Cannot divide by zero.';
      final res = a / b;
      return '$a divided by $b is ${_formatNum(res)}.';
    }

    // Percentage
    final pctMatch = RegExp(
            r'(?:what is|calculate)?\s*(\d+(?:\.\d+)?)\s*(?:%|percent)\s*(?:of)\s*(\d+(?:\.\d+)?)')
        .firstMatch(query);
    if (pctMatch != null) {
      final a = double.parse(pctMatch.group(1)!);
      final b = double.parse(pctMatch.group(2)!);
      final res = (a / 100) * b;
      return '$a% of $b is ${_formatNum(res)}.';
    }

    return null;
  }

  static String? _checkClockAndDate(String lower) {
    if (RegExp(
            r'\b(what time|whats the time|what is the time|current time|tell me the time)\b')
        .hasMatch(lower)) {
      final now = DateTime.now();
      final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
      final minute = now.minute.toString().padLeft(2, '0');
      final amPm = now.hour >= 12 ? 'PM' : 'AM';
      return 'The current time is $hour:$minute $amPm.';
    }

    if (RegExp(
            r"\b(what is the date|whats the date|today'?s date|what day is today|todays day)\b")
        .hasMatch(lower)) {
      final now = DateTime.now();
      const weekdays = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday'
      ];
      const months = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December'
      ];
      final weekday = weekdays[now.weekday - 1];
      final month = months[now.month - 1];
      return 'Today is $weekday, $month ${now.day}, ${now.year}.';
    }

    return null;
  }

  static String _handleConversational(String lower, String original) {
    if (lower.contains('hello') ||
        lower.contains('hi') ||
        lower.contains('hey') ||
        lower.contains('good morning') ||
        lower.contains('good afternoon')) {
      return 'Hello! I am ready. What would you like me to do?';
    }

    if (lower.contains('who are you') ||
        lower.contains('what are you') ||
        lower.contains('your name') ||
        lower.contains('what can you do') ||
        lower.contains('help')) {
      return 'I am your voice action agent. I can take notes, open apps, schedule calendar events, make calls, place or track orders, calculate math, and answer questions. What would you like to do?';
    }

    if (lower.contains('how are you')) {
      return 'I am doing great and ready for your commands! How can I help you today?';
    }

    if (lower.contains('thank')) {
      return "You're very welcome! Let me know if you need anything else.";
    }

    if (lower.contains('joke')) {
      return 'Why do programmers prefer dark mode? Because light attracts bugs!';
    }

    return 'I processed "$original". You can tell me to take notes, open apps, schedule events, or place calls.';
  }

  static String _formatNum(double n) {
    if (n % 1 == 0) return n.toInt().toString();
    return n.toStringAsFixed(2);
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  static String _generateId() =>
      DateTime.now().microsecondsSinceEpoch.toString();
}
