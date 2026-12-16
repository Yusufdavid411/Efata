import 'package:logistics_app/core/services/google_route_service.dart';
import 'package:logistics_app/features/transport/transport_directions_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  test('directions bounds include the device, park, and route points', () {
    final bounds = transportDirectionsBounds(const [
      LatLng(9.1, 7.4),
      LatLng(8.8, 7.6),
      LatLng(9.25, 7.5),
    ])!;
    expect(bounds.southwest, const LatLng(8.8, 7.4));
    expect(bounds.northeast, const LatLng(9.25, 7.6));
    expect(transportDirectionsBounds(const []), isNull);
    final equal = transportDirectionsBounds(const [
      LatLng(9.1, 7.4),
      LatLng(9.1, 7.4),
    ])!;
    expect(equal.northeast.latitude, greaterThan(equal.southwest.latitude));
  });

  test('ETA is displayed as an estimate from the supplied road route', () {
    const route = GoogleRouteResult(
      points: [],
      distanceMeters: 7600,
      durationSeconds: 850,
    );
    expect(transportDriveEstimate(route), 'About 14 min by road · 7.6 km');
  });

  test(
    'passenger location is red and the first eight parks use distinct colors',
    () {
      final hues = List.generate(8, transportParkHue).toSet();
      expect(transportLocationHue, BitmapDescriptor.hueRed);
      expect(hues, hasLength(8));
      expect(hues, isNot(contains(transportLocationHue)));
    },
  );
}
