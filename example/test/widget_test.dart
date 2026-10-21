import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_voice_agent_example/main.dart';

void main() {
  testWidgets('Renders Voice Agent Example App', (WidgetTester tester) async {
    await tester.pumpWidget(const VoiceAgentExampleApp());
    expect(find.text('Flutter Voice Agent Demo'), findsOneWidget);
  });
}
