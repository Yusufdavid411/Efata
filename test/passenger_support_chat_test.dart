import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/features/booking/customer/passenger_account_guides.dart';
import 'package:logistics_app/features/booking/customer/passenger_support_chat.dart';

void main() {
  testWidgets('passenger support opens chat and answers a typed question', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PassengerHelpScreen()));
    expect(find.text('Browse help topics'), findsOneWidget);

    await tester.tap(find.text('Chat with Efata Support'));
    await tester.pumpAndSettle();
    expect(find.byType(PassengerSupportChat), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'My parcel is damaged');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('My parcel is damaged'), findsOneWidget);
    expect(find.textContaining('Keep the order reference'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  test(
    'support distinguishes cancellation, payment and unrecognized issues',
    () {
      expect(
        passengerSupportReply('How to cancel my booking?'),
        contains('Cancel Delivery'),
      );
      expect(
        passengerSupportReply('My transfer left the bank'),
        contains('transaction reference'),
      );
      expect(
        passengerSupportReply('Hello'),
        startsWith('Could you tell me what went wrong?'),
      );
    },
  );
}
