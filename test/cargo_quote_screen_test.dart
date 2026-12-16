import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/transport/cargo_quote_screen.dart';

void main() {
  testWidgets(
    'cargo quote retries keep the same request key and entered details',
    (tester) async {
      final requests = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: CargoQuoteScreen(
            parkId: 'test-park',
            park: 'Test cargo terminal',
            send: (fields) async {
              requests.add(Map<String, dynamic>.of(fields));
              if (requests.length == 1)
                throw StateError('Simulated lost response');
              return {
                'quote': {'id': 'fixture'},
              };
            },
          ),
        ),
      );
      final form = find.byType(TextFormField);
      final sample = [
        'Abuja',
        'Lokoja',
        'Books',
        '40 x 30 x 25 cm',
        '4.25',
        'Collect after 10am',
      ];
      for (var i = 0; i < sample.length; i++) {
        final field = form.at(i);
        await tester.ensureVisible(field);
        await tester.enterText(field, sample[i]);
      }
      final send = find.text('Send quote request');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(requests.single['weightKg'], 4.25);
      expect(requests.single['parkId'], 'test-park');
      final retry = find.text('Retry request');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(requests, hasLength(2));
      expect(requests.last, requests.first);
    },
  );
}
