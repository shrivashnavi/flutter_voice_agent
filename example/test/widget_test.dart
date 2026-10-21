import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent_example/main.dart';

void main() {
  testWidgets('Renders Minimalist Voice Agent Screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const VoiceAgentExampleApp());
    expect(find.text('Voice Agent'), findsOneWidget);
  });
}
