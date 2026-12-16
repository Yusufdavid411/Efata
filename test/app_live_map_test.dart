import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:logistics_app/shared/widgets/app_live_map.dart';

void main() {
  testWidgets('shows an explanation when Android lacks a Maps SDK key', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('com.efata.app/config');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppLiveMap(
            pickupPoint: LatLng(6.5, 3.4),
            dropoffPoint: LatLng(6.6, 3.5),
            driverPoint: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Map unavailable in this build'),
      findsOneWidget,
    );
    expect(find.byType(GoogleMap), findsNothing);
  });
}
