import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swift_counter/main.dart';

void main() {
  testWidgets('renders an injected app screen', (tester) async {
    await tester.pumpWidget(
      SwiftCounterApp(
        home: Scaffold(body: Center(child: Text('SwiftCounter test screen'))),
      ),
    );

    expect(find.text('SwiftCounter test screen'), findsOneWidget);
  });

  testWidgets('changes theme immediately from a descendant context', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      SwiftCounterApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const ValueKey('toggle-theme'),
              onPressed: () => SwiftCounterApp.setThemeMode(ThemeMode.dark),
              child: Text(Theme.of(context).brightness.name),
            ),
          ),
        ),
      ),
    );

    expect(find.text('light'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('toggle-theme')));
    await tester.pump();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(find.text('dark'), findsOneWidget);
  });

  testWidgets('changes currency immediately from a descendant context', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      SwiftCounterApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const ValueKey('change-currency'),
              onPressed: () => SwiftCounterApp.setCurrency(CurrencyFormat.usd),
              child: Text(money(context, 5500)),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Rs 55.00'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('change-currency')));
    await tester.pump();
    expect(find.text(r'$55.00'), findsOneWidget);
  });

  testWidgets('changes item box size immediately from a descendant context', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      SwiftCounterApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const ValueKey('change-item-box-size'),
              onPressed: () =>
                  SwiftCounterApp.setItemBoxSize(ItemBoxSize.large),
              child: Text(ItemBoxSizeScope.of(context).label),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Medium'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('change-item-box-size')));
    await tester.pump();
    expect(find.text('Large'), findsOneWidget);
  });

  test('item box size profiles scale card content together', () {
    expect(
      ItemBoxSize.small.maxCrossAxisExtent(false),
      lessThan(ItemBoxSize.medium.maxCrossAxisExtent(false)),
    );
    expect(
      ItemBoxSize.medium.maxCrossAxisExtent(false),
      lessThan(ItemBoxSize.large.maxCrossAxisExtent(false)),
    );
    expect(
      ItemBoxSize.small.imageHeight(false),
      lessThan(ItemBoxSize.medium.imageHeight(false)),
    );
    expect(
      ItemBoxSize.medium.imageHeight(false),
      lessThan(ItemBoxSize.large.imageHeight(false)),
    );
    expect(
      ItemBoxSize.small.quantityControlExtent(false),
      greaterThanOrEqualTo(48),
    );
    expect(
      ItemBoxSize.medium.quantityControlExtent(false),
      greaterThanOrEqualTo(48),
    );
  });
}
