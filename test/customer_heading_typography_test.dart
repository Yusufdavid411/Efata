import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/features/booking/customer/customer_home_screen.dart';
import 'package:logistics_app/features/booking/customer/widgets/customer_summary_card.dart';
import 'package:logistics_app/shared/theme/efata_theme.dart';

void main() {
  testWidgets('bottom tabs retain title case while page headings are compact', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EfataTheme.build(Brightness.light),
        home: const CustomerHomeScreen(),
      ),
    );
    expect(find.text('Ready to go?'), findsOneWidget);
    expect(find.byTooltip('Show map background'), findsOneWidget);
    expect(
      tester
          .widgetList<NavigationDestination>(find.byType(NavigationDestination))
          .map((item) => item.label),
      ['Dashboard', 'Orders', 'Profile'],
    );
    await tester.tap(find.text('Orders'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.widgetWithText(AppBar, 'Orders'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        theme: EfataTheme.build(Brightness.light),
        home: const Scaffold(body: CustomerSummaryCard(orders: [])),
      ),
    );
    expect(
      tester.widget<Text>(find.text('DELIVERY OVERVIEW')).style?.fontSize,
      16,
    );
  });
}
