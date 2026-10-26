import 'voice_agent_tool.dart';

/// Pre-configured standard action tools for common real-world agent tasks:
/// Calendar, Notes, Phone Calls, App Launching, Screen Navigation, and E-Commerce Orders.
class StandardDeviceTools {
  /// Tool that enables the agent to navigate within the Flutter application.
  /// (e.g. "Take me to settings", "Open my cart", "Go to profile").
  static VoiceAgentTool appNavigation({
    required Future<String> Function(String destination) onNavigate,
  }) {
    return VoiceAgentTool(
      name: 'navigate_to_screen',
      description:
          'Navigates the user to a specific screen or section inside the app (e.g. "cart", "profile", "settings", "orders").',
      parameters: {
        'type': 'object',
        'properties': {
          'destination': {
            'type': 'string',
            'description':
                'Target screen name or route path (e.g. "settings", "/cart", "profile").',
          },
        },
        'required': ['destination'],
      },
      handler: (args) async {
        final destination = args['destination']?.toString() ?? 'home';
        return await onNavigate(destination);
      },
    );
  }

  /// Tool that enables the agent to take or create notes.
  static VoiceAgentTool createNote({
    required Future<String> Function(String title, String content) onSave,
  }) {
    return VoiceAgentTool(
      name: 'create_note',
      description: 'Creates a new note or memo with a title and body text.',
      parameters: {
        'type': 'object',
        'properties': {
          'title': {
            'type': 'string',
            'description': 'The title or subject of the note.',
          },
          'content': {
            'type': 'string',
            'description':
                'The detailed content, body, or bullet points of the note.',
          },
        },
        'required': ['title', 'content'],
      },
      handler: (args) async {
        final title = args['title']?.toString() ?? 'Untitled Note';
        final content = args['content']?.toString() ?? '';
        return await onSave(title, content);
      },
    );
  }

  /// Tool that enables the agent to schedule or open the calendar.
  static VoiceAgentTool calendarSchedule({
    required Future<String> Function(
            String eventTitle, String? dateTime, String? duration)
        onSchedule,
  }) {
    return VoiceAgentTool(
      name: 'schedule_calendar_event',
      description:
          'Schedules an event, meeting, or reminder on the user calendar.',
      parameters: {
        'type': 'object',
        'properties': {
          'title': {
            'type': 'string',
            'description': 'Title or summary of the meeting/event.',
          },
          'date_time': {
            'type': 'string',
            'description':
                'Target date and time (e.g. "tomorrow at 3pm" or ISO format).',
          },
          'duration': {
            'type': 'string',
            'description': 'Optional duration (e.g. "30 minutes", "1 hour").',
          },
        },
        'required': ['title', 'date_time'],
      },
      handler: (args) async {
        final title = args['title']?.toString() ?? 'Event';
        final dateTime = args['date_time']?.toString();
        final duration = args['duration']?.toString();
        return await onSchedule(title, dateTime, duration);
      },
    );
  }

  /// Tool that enables the agent to initiate phone calls to a contact or number.
  ///
  /// Asks the user to confirm before calling unless [requiresConfirmation] is false.
  static VoiceAgentTool phoneCall({
    required Future<String> Function(String target, bool isPhoneNumber) onCall,
    bool requiresConfirmation = true,
  }) {
    return VoiceAgentTool(
      name: 'make_phone_call',
      description:
          'Initiates a phone call to a specified phone number or contact name.',
      requiresConfirmation: requiresConfirmation,
      parameters: {
        'type': 'object',
        'properties': {
          'target': {
            'type': 'string',
            'description':
                'The phone number (e.g. "+15551234567") or person name (e.g. "Dr. Sarah", "Mom").',
          },
          'is_phone_number': {
            'type': 'boolean',
            'description':
                'True if target is numeric digits/phone number, false if contact name.',
          },
        },
        'required': ['target'],
      },
      handler: (args) async {
        final target = args['target']?.toString() ?? '';
        final isPhone = args['is_phone_number'] == true ||
            RegExp(r'^\+?[0-9\s\-()]+$').hasMatch(target);
        return await onCall(target, isPhone);
      },
    );
  }

  /// Tool that enables the agent to check the status of orders or tracking.
  static VoiceAgentTool checkOrderStatus({
    required Future<String> Function(String orderId) onCheck,
  }) {
    return VoiceAgentTool(
      name: 'check_order_status',
      description: 'Checks the delivery or payment status of an order ID.',
      parameters: {
        'type': 'object',
        'properties': {
          'order_id': {
            'type': 'string',
            'description':
                'The order identifier or tracking code (e.g. "ORD-9912").',
          },
        },
        'required': ['order_id'],
      },
      handler: (args) async {
        final orderId = args['order_id']?.toString() ?? '';
        return await onCheck(orderId);
      },
    );
  }

  /// Tool that enables the agent to place an order for items or services.
  ///
  /// Asks the user to confirm before ordering unless [requiresConfirmation] is false.
  static VoiceAgentTool placeOrder({
    required Future<String> Function(
            String item, int quantity, String? instructions)
        onPlaceOrder,
    bool requiresConfirmation = true,
  }) {
    return VoiceAgentTool(
      name: 'place_order',
      requiresConfirmation: requiresConfirmation,
      description:
          'Places a new order or purchase request for a specified item or service.',
      parameters: {
        'type': 'object',
        'properties': {
          'item': {
            'type': 'string',
            'description': 'The name of the item or product to order.',
          },
          'quantity': {
            'type': 'integer',
            'description': 'The quantity of items to order (default 1).',
          },
          'instructions': {
            'type': 'string',
            'description': 'Optional delivery notes or special instructions.',
          },
        },
        'required': ['item'],
      },
      handler: (args) async {
        final item = args['item']?.toString() ?? 'Item';
        final quantity = int.tryParse(args['quantity']?.toString() ?? '1') ?? 1;
        final instructions = args['instructions']?.toString();
        return await onPlaceOrder(item, quantity, instructions);
      },
    );
  }

  /// Tool that enables the agent to launch or navigate to an app or URL.
  static VoiceAgentTool launchApp({
    required Future<String> Function(String appNameOrUrl) onLaunch,
  }) {
    return VoiceAgentTool(
      name: 'open_application',
      description:
          'Opens a target app (e.g. "WhatsApp", "Maps", "Settings") or external URL.',
      parameters: {
        'type': 'object',
        'properties': {
          'target': {
            'type': 'string',
            'description': 'The app name or web URL to launch.',
          },
        },
        'required': ['target'],
      },
      handler: (args) async {
        final target = args['target']?.toString() ?? '';
        return await onLaunch(target);
      },
    );
  }
}
