import 'package:flutter_test/flutter_test.dart';
import 'package:swift_counter/main.dart';

void main() {
  testWidgets('shows the SwiftCounter sales screen', (tester) async {
    await tester.pumpWidget(const SwiftCounterApp());

    expect(find.text('SwiftCounter'), findsOneWidget);
    expect(find.text('Sell'), findsAtLeastNWidgets(1));
    expect(find.text('Coffee'), findsOneWidget);
  });
}
