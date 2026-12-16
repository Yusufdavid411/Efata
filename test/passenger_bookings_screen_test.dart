import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/features/transport/passenger_bookings_screen.dart';

Map<String, dynamic> booking(String reference, String status, bool active) => {
  'reference': reference,
  'status': status,
  'active': active,
  'destination': 'Abuja for $reference',
  'companyName': 'Pilot Transport',
  'parkName': 'Lokoja Main Park',
  'parkAddress': 'New Market Road',
  'parkLat': 7.8,
  'parkLng': 6.7,
  'boardingAt': '2026-12-19T06:30:00Z',
  'departureAt': '2026-12-19T07:00:00Z',
};

Future<Map<String, dynamic>> emptyUpdates(String reference) async => {
  'booking': {'reference': reference, 'canSend': false},
  'messages': [],
};

Future<Map<String, dynamic>> unusedSend({
  required String reference,
  required String body,
  required String clientKey,
}) async => throw StateError('Unexpected send');

Future<void> scrollTripTo(WidgetTester tester, Finder target, double delta) =>
    tester.scrollUntilVisible(
      target,
      delta,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );

void main() {
  testWidgets(
    'dashboard shows confirmed active trips and archives completed and expired',
    (tester) async {
      final requests = <({String scope, int page})>[];
      var complete = false;
      var refreshVersion = 0;
      late StateSetter refreshParent;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, refresh) {
                refreshParent = refresh;
                return PassengerBookingsSection(
                  readBookings:
                      ({String scope = 'active', int page = 1}) async {
                        requests.add((scope: scope, page: page));
                        return {
                          'bookings': [
                            if (scope == 'active') ...[
                              booking(
                                'current',
                                complete ? 'completed' : 'scheduled',
                                !complete,
                              ),
                              booking('expired', 'expired', true),
                              booking('unknown', 'pending', true),
                            ] else ...[
                              booking('current', 'completed', false),
                              booking('old', 'expired', false),
                            ],
                          ],
                        };
                      },
                  readCommunications: emptyUpdates,
                  sendMessage: unusedSend,
                  refreshVersion: refreshVersion,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Abuja for current'), findsOneWidget);
      expect(find.textContaining('Lokoja Main Park'), findsOneWidget);
      expect(find.textContaining('WAT'), findsOneWidget);
      expect(find.textContaining('Confirmed · Scheduled'), findsOneWidget);
      expect(find.text('Abuja for expired'), findsNothing);
      expect(find.text('Abuja for unknown'), findsNothing);
      complete = true;
      refreshParent(() => refreshVersion++);
      await tester.pumpAndSettle();
      expect(find.text('Abuja for current'), findsNothing);

      await tester.tap(find.text('Trip history'));
      await tester.pumpAndSettle();
      expect(find.text('Abuja for current'), findsOneWidget);
      expect(find.text('Abuja for old'), findsOneWidget);
      expect(find.textContaining('Expired'), findsOneWidget);
      expect(requests, [
        (scope: 'active', page: 1),
        (scope: 'active', page: 1),
        (scope: 'history', page: 1),
      ]);
    },
  );

  testWidgets(
    'details show only this booking, route to its park and retry messages idempotently',
    (tester) async {
      final reads = <String>[];
      final sends = <({String ref, String body, String key})>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PassengerBookingDetailsScreen(
            booking: PassengerBooking(booking('selected', 'scheduled', true)),
            readCommunications: (reference) async {
              reads.add(reference);
              return {
                'booking': {
                  'reference': reference,
                  'canSend': true,
                  'tripStatus': 'scheduled',
                },
                'messages': [
                  {
                    'kind': 'notice',
                    'authorKind': 'company',
                    'body': 'Board at Gate 2',
                  },
                  {
                    'kind': 'message',
                    'authorKind': 'passenger',
                    'body': 'Is Gate 2 open?',
                  },
                ],
              };
            },
            sendMessage:
                ({
                  required reference,
                  required body,
                  required clientKey,
                }) async {
                  sends.add((ref: reference, body: body, key: clientKey));
                  if (sends.length == 1) {
                    throw StateError('Connection interrupted');
                  }
                  return {
                    'message': {'id': 'acknowledged'},
                  };
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trip details'), findsOneWidget);
      expect(find.text('Departure park'), findsOneWidget);
      expect(find.text('Company announcements'), findsOneWidget);
      expect(find.text('Directions to this park'), findsOneWidget);
      await scrollTripTo(tester, find.text('Board at Gate 2'), 150);
      expect(find.text('Board at Gate 2'), findsOneWidget);
      await scrollTripTo(tester, find.byType(TextField), 150);
      await tester.enterText(find.byType(TextField), '  Thanks  ');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await scrollTripTo(tester, find.text('Send message'), 150);
      await tester.tap(find.text('Send message'));
      await tester.pumpAndSettle();
      expect(sends, hasLength(1));
      await scrollTripTo(
        tester,
        find.text('Couldn’t send your message. Try again.'),
        -100,
      );
      expect(
        find.text('Couldn’t send your message. Try again.'),
        findsOneWidget,
      );
      await scrollTripTo(tester, find.text('Send message'), 120);
      await tester.tap(find.text('Send message'));
      await tester.pumpAndSettle();
      expect(sends.length, 2);
      expect(sends.first, sends.last);
      expect(sends.first.ref, 'selected');
      expect(sends.first.body, 'Thanks');
      expect(
        sends.first.key,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(reads, ['selected', 'selected']);
    },
  );

  testWidgets('archived trip messages are read-only', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PassengerBookingDetailsScreen(
          booking: PassengerBooking(booking('old', 'completed', false)),
          readCommunications: emptyUpdates,
          sendMessage: unusedSend,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await scrollTripTo(
      tester,
      find.text('Messages for past or closed trips are read-only.'),
      150,
    );
    expect(
      find.text('Messages for past or closed trips are read-only.'),
      findsOneWidget,
    );
  });
}
