import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/shared/widgets/map_overlay_hit_gate.dart';

void main() {
  testWidgets(
    'dashboard gaps reach map while card taps and drags stay above it',
    (tester) async {
      int mapTaps = 0, cardTaps = 0, mapDrags = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => mapTaps++,
                    onPanUpdate: (_) => mapDrags++,
                    child: const ColoredBox(color: Colors.blue),
                  ),
                ),
                Positioned.fill(
                  child: MapOverlayHitGate(
                    enabled: true,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          MapOverlayContent(
                            child: SizedBox(
                              width: 240,
                              height: 90,
                              child: GestureDetector(
                                onTap: () => cardTaps++,
                                child: const ColoredBox(color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(height: 400),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tapAt(const Offset(400, 200));
      expect(mapTaps, 1);
      final card = find.byType(MapOverlayContent);
      await tester.tap(card);
      expect(cardTaps, 1);
      expect(mapTaps, 1);
      await tester.dragFrom(const Offset(400, 230), const Offset(55, 20));
      expect(mapDrags, greaterThan(0));
      final before = mapDrags;
      await tester.drag(card, const Offset(0, 35));
      expect(mapDrags, before);
    },
  );
}
