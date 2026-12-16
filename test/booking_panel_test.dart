import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/features/booking/customer/widgets/booking_panel.dart';
import 'package:logistics_app/shared/theme/efata_theme.dart';

void main() {
  final handle = find.byKey(const ValueKey('booking-panel-handle'));
  const compact = BookingPanelStop.compact;
  const review = BookingPanelStop.review;
  const expanded = BookingPanelStop.expanded;

  Future<void> mount(
    WidgetTester tester, {
    double scale = 1,
    bool reduced = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: EfataTheme.build(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: const _Fixture(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dragging snaps, opens the map and never submits the booking', (
    tester,
  ) async {
    await mount(tester);
    final state = tester.state<_FixtureState>(find.byType(_Fixture));
    final confirm = find.text('Request ride').hitTestable();
    expect(confirm, findsOneWidget);
    expect(tester.getTopLeft(handle).dy, closeTo(700 * .54, 1));
    await tester.drag(handle, const Offset(0, 245));
    await tester.pumpAndSettle();
    expect(state.stop, compact);
    expect(tester.getTopLeft(handle).dy, closeTo(700 - 72, 1));
    expect(confirm, findsNothing);
    expect(find.text('₦4,500').hitTestable(), findsOneWidget);
    await tester.tapAt(const Offset(100, 540));
    await tester.pumpAndSettle();
    expect(state.pins, 1);
    expect(state.stop, review);
    expect(tester.getTopLeft(handle).dy, closeTo(700 * .54, 1));
    await tester.drag(handle, const Offset(0, -330));
    await tester.pumpAndSettle();
    expect(state.stop, expanded);
    expect(tester.getTopLeft(handle).dy, closeTo(0, 1));
    expect(confirm, findsOneWidget);
    await tester.drag(find.text('Vehicle and payment'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Vehicle and payment').hitTestable(), findsNothing);
    await tester.drag(handle, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(state.stop, compact);
    expect(state.requests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'arrows, handle taps, and form editing preserve the booking at large text',
    (tester) async {
      await mount(tester, scale: 1.7, reduced: true);
      final state = tester.state<_FixtureState>(find.byType(_Fixture));
      await tester.tap(find.byTooltip('Expand booking panel'));
      await tester.pumpAndSettle();
      expect(state.stop, expanded);
      await tester.enterText(find.byType(TextField), 'Green suitcase');
      state.edit(true);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide keyboard'), findsOneWidget);
      await tester.tap(find.byTooltip('Hide keyboard'));
      state.edit(false);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Minimise booking panel'));
      await tester.pumpAndSettle();
      expect(state.stop, compact);
      await tester.tapAt(tester.getTopLeft(handle) + const Offset(70, 26));
      await tester.pumpAndSettle();
      expect(state.stop, review);
      state.edit(true);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, closeTo(0, 1));
      state.edit(false);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, closeTo(700 * .54, 1));
      expect(find.text('Green suitcase'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _Fixture extends StatefulWidget {
  const _Fixture();
  @override
  State<_Fixture> createState() => _FixtureState();
}

class _FixtureState extends State<_Fixture> {
  BookingPanelStop stop = BookingPanelStop.review;
  bool editing = false;
  int pins = 0;
  int requests = 0;
  void edit(bool value) => setState(() => editing = value);

  @override
  Widget build(BuildContext context) => Material(
    child: Padding(
      padding: EdgeInsets.only(bottom: editing ? 320 : 0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              pins++;
              stop = BookingPanelStop.review;
            }),
          ),
          BookingPanel(
            stop: stop,
            onSettled: (value) => setState(() => stop = value),
            editing: editing,
            title: 'Efata Executive',
            amount: '₦4,500',
            action: FilledButton(
              onPressed: () => requests++,
              child: const Text('Request ride'),
            ),
            child: const Column(
              children: [
                Text('Vehicle and payment'),
                TextField(),
                SizedBox(height: 950),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
