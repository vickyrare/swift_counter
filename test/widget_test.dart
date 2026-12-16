import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swift_counter/main.dart';

void main() {
  testWidgets('renders an injected app screen', (tester) async {
    await tester.pumpWidget(
      const SwiftCounterApp(
        home: Scaffold(body: Center(child: Text('SwiftCounter test screen'))),
      ),
    );

    expect(find.text('SwiftCounter test screen'), findsOneWidget);
  });
}
