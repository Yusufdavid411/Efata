import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';

void main() {
  for (final driver in [false, true]) {
    final middle = driver ? 'Jobs' : 'Orders';
    testWidgets('$middle bar ignores only the status bar inset', (tester) async {
      var selected = 0;
      for (final keyboard in [0.0, 240.0]) {
        final bottom = keyboard == 0 ? 24.0 : 0.0;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(800, 600),
                padding: EdgeInsets.only(top: 48, bottom: bottom),
                viewPadding: const EdgeInsets.only(top: 48, bottom: 24),
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: DashboardStage(
                driver: driver,
                index: 0,
                onTab: (index) => selected = index,
                home: (_, _) => const SizedBox(),
                history: const SizedBox(),
                profile: const SizedBox(),
              ),
            ),
          ),
        );
        final bar = find.byType(NavigationBar);
        expect(tester.getSize(bar).height, 78 + bottom);
        expect(MediaQuery.viewInsetsOf(tester.element(bar)).bottom, keyboard);
        expect(find.text('Dashboard'), findsOneWidget);
        expect(find.text('Profile'), findsOneWidget);
        await tester.tap(find.text(middle));
        expect(selected, 1);
        selected = 0;
      }
    });
  }

  testWidgets(
    'open and reverse keep the same map and move each control to its edge',
    (tester) async {
      final key = GlobalKey<DashboardStageState>();
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardStage(
            key: key,
            driver: true,
            index: 0,
            onTab: (_) {},
            home: (mapMode, toggle) => Column(
              children: [
                DashboardMotion(
                  edge: AxisDirection.up,
                  child: TextButton(
                    onPressed: toggle,
                    child: Text(mapMode ? 'Map' : 'White'),
                  ),
                ),
                const DashboardMotion(child: Text('Cards')),
                const DashboardMotion(
                  edge: AxisDirection.right,
                  child: Text('Assistant'),
                ),
              ],
            ),
            history: const SizedBox(),
            profile: const SizedBox(),
          ),
        ),
      );
      final map = tester.state(find.byType(GoogleMap));
      await tester.tap(find.text('White'));
      await tester.pumpAndSettle();
      double top(String label) => tester.getCenter(find.text(label)).dy;
      double left(String label) => tester.getCenter(find.text(label)).dx;
      final header = top('Map'),
          cards = left('Cards'),
          assistant = left('Assistant'),
          nav = top('Dashboard');
      final result = key.currentState!.open(
        const MapWorkspace(
          title: Text('Inside'),
          body: Stack(
            children: [
              DashboardMapLayer(
                map: GoogleMap(
                  initialCameraPosition: CameraPosition(target: LatLng(9, 7)),
                ),
              ),
              DashboardMotion(edge: AxisDirection.down, child: Text('Panel')),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(top('Map'), lessThan(header));
      expect(left('Cards'), lessThan(cards));
      expect(left('Assistant'), greaterThan(assistant));
      expect(top('Dashboard'), greaterThan(nav));
      final start = top('Panel');
      await tester.pumpAndSettle();
      expect(top('Panel'), lessThan(start));
      expect(tester.state(find.byType(GoogleMap)), same(map));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await result;
      expect(find.text('Inside'), findsNothing);
      expect(tester.state(find.byType(GoogleMap)), same(map));
      expect(top('Map'), header);
      expect(left('Cards'), cards);
      expect(left('Assistant'), assistant);
      expect(top('Dashboard'), nav);
    },
  );
}
