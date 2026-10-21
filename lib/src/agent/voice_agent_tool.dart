import 'dart:async';
import 'package:flutter/foundation.dart';

/// A function or action capability that the Voice Agent can invoke on device or via API.
///
/// Enables the AI to act as a proper agent: open apps, create notes, place orders,
/// make phone calls, or query databases.
@immutable
class VoiceAgentTool {
  /// Unique identifier of the tool (e.g. `create_note`, `make_phone_call`, `open_calendar`).
  final String name;

  /// Clear natural language description of what this tool does and when to call it.
  final String description;

  /// JSON Schema definition of parameters accepted by this tool.
  final Map<String, dynamic> parameters;

  /// If true, the agent pauses and asks the user for confirmation before executing.
  /// Useful for sensitive actions like placing orders, making payments, or calling numbers.
  final bool requiresConfirmation;

  /// Human-friendly confirmation prompt shown to user (e.g. "Do you want me to call +123456789?").
  final String? confirmationMessage;

  /// Execution handler invoked with parsed arguments. Returns a result (String, Map, etc.)
  /// that is reported back to the LLM.
  final Future<dynamic> Function(Map<String, dynamic> arguments) handler;

  /// Creates a [VoiceAgentTool].
  const VoiceAgentTool({
    required this.name,
    required this.description,
    this.parameters = const {
      'type': 'object',
      'properties': {},
    },
    this.requiresConfirmation = false,
    this.confirmationMessage,
    required this.handler,
  });

  /// Serializes to the standard OpenAI / Hugging Face function definition schema.
  Map<String, dynamic> toFunctionSchema() {
    return {
      'type': 'function',
      'function': {
        'name': name,
        'description': description,
        'parameters': parameters,
      },
    };
  }
}

/// Represents an active request from the AI model to execute a specific tool.
@immutable
class VoiceAgentToolCall {
  /// Unique identifier of this invocation (e.g. `call_abc123`).
  final String id;

  /// Name of the tool to be executed.
  final String name;

  /// Parsed JSON arguments passed by the model.
  final Map<String, dynamic> arguments;

  /// Optional confirmation state.
  final bool isConfirmed;

  /// Creates a [VoiceAgentToolCall].
  const VoiceAgentToolCall({
    required this.id,
    required this.name,
    required this.arguments,
    this.isConfirmed = false,
  });

  /// Copies tool call with updated confirmation state.
  VoiceAgentToolCall copyWith({bool? isConfirmed}) {
    return VoiceAgentToolCall(
      id: id,
      name: name,
      arguments: arguments,
      isConfirmed: isConfirmed ?? this.isConfirmed,
    );
  }

  @override
  String toString() =>
      'VoiceAgentToolCall(id: $id, name: $name, args: $arguments)';
}

/// The result returned after executing a [VoiceAgentTool].
@immutable
class VoiceAgentToolResult {
  /// ID matching the original [VoiceAgentToolCall.id].
  final String toolCallId;

  /// Name of the tool that ran.
  final String name;

  /// The result object or message returned by handler.
  final dynamic result;

  /// Whether execution completed without errors.
  final bool isSuccess;

  /// Error message if execution threw an exception.
  final String? error;

  /// Creates a [VoiceAgentToolResult].
  const VoiceAgentToolResult({
    required this.toolCallId,
    required this.name,
    this.result,
    this.isSuccess = true,
    this.error,
  });

  /// Formats result for returning to the LLM conversation loop.
  Map<String, dynamic> toToolMessage() {
    return {
      'role': 'tool',
      'tool_call_id': toolCallId,
      'name': name,
      'content':
          isSuccess ? (result?.toString() ?? 'Success') : 'Error: $error',
    };
  }
}
