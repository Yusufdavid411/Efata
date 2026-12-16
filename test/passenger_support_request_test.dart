import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/features/booking/customer/passenger_account_guides.dart';

void main() {
  testWidgets('reports a selected delivery and opens the saved staff thread', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const orderId = '019cf0d2-bc96-4235-a477-2c362396f77c';
    String? requestId;
    final api = EfataApiClient(
      tokenProvider: ({required refresh}) async => 'test-token',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/orders') {
          return http.Response(
            jsonEncode({
              'orders': [
                {
                  'id': orderId,
                  'pickup': 'Garki',
                  'dropoff': 'Wuse',
                  'status': 'completed',
                },
              ],
            }),
            200,
          );
        }
        expect(request.url.path, '/api/support');
        if (request.method == 'POST') {
          final fields = jsonDecode(request.body) as Map<String, dynamic>;
          expect(fields['action'], 'create');
          expect(fields['topic'], 'delivery');
          expect(fields['orderId'], orderId);
          expect(fields['photos'], isEmpty);
          expect(fields['subject'], 'Delivery issue');
          requestId = fields['id'] as String;
          return http.Response(
            jsonEncode({
              'request': {'id': requestId},
            }),
            201,
          );
        }
        expect(request.url.queryParameters['id'], requestId);
        return http.Response(
          jsonEncode({
            'request': {
              'reference': 'SUP-42',
              'subject': 'Delivery issue',
              'status': 'open',
            },
            'messages': [
              {'senderRole': 'customer', 'body': 'The parcel did not arrive.'},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(home: PassengerHelpScreen(apiClient: api)),
    );
    await tester.tap(find.text('Report a delivery issue'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Garki → Wuse · 019cf0d2').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Delivery issue');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'The parcel did not arrive.',
    );
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();
    expect(find.text('SUP-42 · Open'), findsOneWidget);
    expect(find.text('The parcel did not arrive.'), findsOneWidget);
    expect(find.text('Reply to Efata staff'), findsOneWidget);
  });
}
