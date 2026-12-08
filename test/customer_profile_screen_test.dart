import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/features/booking/customer/customer_profile_screen.dart';

void main() {
  testWidgets(
    'saving a name refreshes the profile header and closes the editor',
    (tester) async {
      final client = EfataApiClient(
        tokenProvider: ({required refresh}) async => 'test-token',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/me');
          if (request.method == 'PATCH') {
            expect(jsonDecode(request.body), {'name': 'Alex Morgan'});
          }
          return http.Response(
            jsonEncode({
              'account': {
                'uid': 'test-customer',
                'email': 'customer@example.com',
                'displayName': request.method == 'PATCH'
                    ? 'Alex Morgan'
                    : 'Alex',
              },
            }),
            200,
          );
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerProfileScreen(embedded: true, apiClient: client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('Passenger'), findsNothing);

      await tester.tap(find.text('Profile Info'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Alex Morgan');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Alex Morgan'), findsNWidgets(2));
      expect(find.text('Save Changes'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reopening Profile Info fetches the latest email', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var email = 'before@example.com';
    var reads = 0;
    final client = EfataApiClient(
      tokenProvider: ({required refresh}) async => 'test-token',
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/me');
        reads++;
        return http.Response(
          jsonEncode({
            'account': {
              'uid': 'test-customer',
              'email': email,
              'displayName': 'Alex',
            },
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerProfileScreen(embedded: true, apiClient: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile Info'));
    await tester.pumpAndSettle();
    expect(find.text('before@example.com'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    email = 'after@example.com';
    final readsBeforeReopening = reads;
    await tester.tap(find.text('Profile Info'));
    await tester.pumpAndSettle();
    expect(reads, readsBeforeReopening + 1);
    expect(find.text('after@example.com'), findsOneWidget);
    expect(find.text('before@example.com'), findsNothing);
  });

  testWidgets('Profile Info photo icon opens the camera and gallery choices', (
    tester,
  ) async {
    final client = EfataApiClient(
      tokenProvider: ({required refresh}) async => 'test-token',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'account': {
              'uid': 'test-customer',
              'email': 'customer@example.com',
              'displayName': 'Alex',
            },
          }),
          200,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerProfileScreen(embedded: true, apiClient: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile Info'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change profile photo'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
  });

  testWidgets('email change only sends after explicit confirmation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var requests = 0;
    final client = EfataApiClient(
      tokenProvider: ({required refresh}) async => 'test-token',
      httpClient: MockClient((request) async {
        if (request.method == 'PATCH') {
          requests++;
          expect(jsonDecode(request.body), {'email': 'after@example.com'});
          return http.Response('{"confirmationRequired":true}', 202);
        }
        return http.Response(
          jsonEncode({
            'account': {
              'uid': 'test-customer',
              'email': 'before@example.com',
              'displayName': 'Alex',
            },
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerProfileScreen(embedded: true, apiClient: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile Info'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'after@example.com');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Change your email?'), findsOneWidget);
    expect(requests, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests, 0);
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send confirmation emails'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('before@example.com'), findsOneWidget);
  });
}
