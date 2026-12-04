import 'package:flutter_test/flutter_test.dart';
import 'package:rescue_vision/main.dart';

void main() {
  testWidgets('Home offers offline photo analysis', (tester) async {
    await tester.pumpWidget(const RescueVisionApp());
    expect(find.text('Rescue Vision'), findsOneWidget);
    expect(find.text('Choose photo'), findsOneWidget);
  });
}
