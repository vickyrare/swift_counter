import 'package:flutter_test/flutter_test.dart';
import 'package:swift_counter/main.dart';

void main() {
  testWidgets('shows the SwiftCounter sales screen', (tester) async {
    await tester.pumpWidget(const SwiftCounterApp());

    expect(find.text('SwiftCounter'), findsOneWidget);
    expect(find.text('Sell'), findsAtLeastNWidgets(1));
    expect(find.text('Coffee'), findsOneWidget);
  });

  testWidgets('removes an item from the cart', (tester) async {
    await tester.pumpWidget(const SwiftCounterApp());

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cart (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Coffee'));
    await tester.pumpAndSettle();

    expect(find.text('Add items to begin a sale.'), findsOneWidget);
  });
}
