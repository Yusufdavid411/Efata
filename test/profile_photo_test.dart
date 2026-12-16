import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/shared/widgets/profile_photo.dart';

class _ControlledPhoto extends ImageProvider<_ControlledPhoto> {
  final result = Completer<ImageInfo>();
  @override
  Future<_ControlledPhoto> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _ControlledPhoto key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(result.future);
}

Widget _host(Widget photo) => MaterialApp(
  home: Scaffold(body: Center(child: photo)),
);

void main() {
  testWidgets(
    'shows shimmer while loading and removes it on the first photo frame',
    (tester) async {
      final provider = _ControlledPhoto();
      await tester.pumpWidget(_host(ProfilePhoto(imageProvider: provider)));
      expect(find.bySemanticsLabel('Loading profile photo'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline), findsNothing);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
      final picture = recorder.endRecording();
      provider.result.complete(ImageInfo(image: picture.toImageSync(2, 2)));
      picture.dispose();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading profile photo'), findsNothing);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    },
  );

  testWidgets('uses a neutral avatar for missing and failed photos', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const ProfilePhoto(url: '  ')));
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    final provider = _ControlledPhoto();
    await tester.pumpWidget(_host(ProfilePhoto(imageProvider: provider)));
    provider.result.completeError(StateError('test image unavailable'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading profile photo'), findsNothing);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
