import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Marks actual dashboard content, excluding empty scroll-view space.
class MapOverlayContent extends SingleChildRenderObjectWidget {
  const MapOverlayContent({super.key, required super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => _Content();
}

class _Content extends RenderProxyBox {}

/// Empty gaps pass through to the persistent map; controls keep their gestures.
class MapOverlayHitGate extends SingleChildRenderObjectWidget {
  const MapOverlayHitGate({
    super.key,
    required this.enabled,
    required super.child,
  });
  final bool enabled;
  @override
  RenderProxyBox createRenderObject(BuildContext context) => _Gate(enabled);
  @override
  void updateRenderObject(BuildContext context, covariant _Gate renderObject) =>
      renderObject.enabled = enabled;
}

class _Gate extends RenderProxyBox {
  _Gate(this.enabled);
  bool enabled;
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!enabled) return super.hitTest(result, position: position);
    final local = BoxHitTestResult();
    final hit = super.hitTest(local, position: position);
    if (!hit || !local.path.any((entry) => entry.target is _Content))
      return false;
    return super.hitTest(result, position: position);
  }
}
