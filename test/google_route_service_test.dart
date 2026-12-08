import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logistics_app/core/services/google_route_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'retries an unavailable road route and decodes the detailed polyline',
    () async {
      const config = MethodChannel('com.efata.app/config');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(config, (_) async => 'test-key');
      addTearDown(() => messenger.setMockMethodCallHandler(config, null));
      var requests = 0;

      await http.runWithClient(
        () async {
          Future<GoogleRouteResult?> getRoute() =>
              GoogleRouteService.routeBetween(
                pickup: const LatLng(38.5, -120.2),
                dropoff: const LatLng(43.252, -126.453),
              );
          expect(await getRoute(), isNull);
          final route = await getRoute();
          expect(route?.points, const [
            LatLng(38.5, -120.2),
            LatLng(40.7, -120.95),
            LatLng(43.252, -126.453),
          ]);
          expect(await getRoute(), same(route));
          expect(requests, 2);
        },
        () => MockClient((request) async {
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          expect(request.url.host, 'routes.googleapis.com');
          expect(payload['polylineQuality'], 'HIGH_QUALITY');
          expect(payload['origin']['location']['latLng']['latitude'], 38.5);
          expect(
            payload['destination']['location']['latLng']['latitude'],
            43.252,
          );
          if (++requests == 1) return http.Response('{}', 503);
          return http.Response(
            jsonEncode({
              'routes': [
                {
                  'distanceMeters': 1000,
                  'duration': '120s',
                  'polyline': {
                    'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
    },
  );
}
