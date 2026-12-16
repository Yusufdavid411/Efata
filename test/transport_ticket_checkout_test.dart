import 'package:logistics_app/features/transport/transport_ticket_checkout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _reference = 'efata-1234567890abcdef1234567890abcdef';

Map<String, dynamic> _receipt(String status, {String? url}) => {
  'result': {
    'reference': _reference,
    'status': status,
    'totalKobo': '1700000',
    'seats': 2,
    if (url != null) 'checkoutUrl': url,
  },
};

void main() {
  testWidgets(
    'shows server price and checks the provider-backed ticket status',
    (tester) async {
      var checks = 0;
      Uri? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransportTicketCheckout(
              prepare: () async => _receipt(
                'pending',
                url: 'https://checkout.paystack.com/sandbox',
              ),
              verify: (reference) async {
                expect(reference, _reference);
                return _receipt(++checks == 1 ? 'pending' : 'confirmed');
              },
              openCheckout: (url) async {
                opened = url;
                return true;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Prepare test checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Test total: ₦17000.00'), findsOneWidget);
      expect(find.text('Seats: 2'), findsOneWidget);
      expect(opened, isNull);
      await tester.tap(find.text('Open Paystack test checkout'));
      await tester.pumpAndSettle();
      expect(opened?.host, 'checkout.paystack.com');
      expect(find.text('Test ticket confirmed.'), findsNothing);
      await tester.tap(find.text('Check payment status'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Payment is not confirmed yet'),
        findsOneWidget,
      );
      await tester.tap(find.text('Check payment status'));
      await tester.pumpAndSettle();
      expect(find.text('Test ticket confirmed.'), findsOneWidget);
      expect(find.text('Open Paystack test checkout'), findsNothing);
    },
  );

  testWidgets('does not open an unexpected provider link', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransportTicketCheckout(
            prepare: () async => _receipt(
              'pending',
              url: 'https://checkout.paystack.com.example.invalid/test',
            ),
            verify: (_) async => _receipt('confirmed'),
            openCheckout: (_) async => throw StateError('Unexpected URL'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Prepare test checkout'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn’t prepare'), findsOneWidget);
    expect(find.text('Open Paystack test checkout'), findsNothing);
  });
}
