import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/app.dart';

void main() {
  testWidgets('Shows the project name', (tester) async {
    await tester.pumpWidget(const NexusApp());
    expect(find.text('NEXUS Remote'), findsOneWidget);
  });
}
