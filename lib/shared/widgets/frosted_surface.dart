import 'dart:ui';
import 'package:flutter/material.dart';

class FrostedSurface extends StatelessWidget {
  const FrostedSurface({
    super.key,
    required this.child,
    this.color,
    this.shape,
    this.clipBehavior = Clip.antiAlias,
  });
  final Widget child;
  final Color? color;
  final ShapeBorder? shape;
  final Clip clipBehavior;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Material(
        color: color ?? Colors.white.withValues(alpha: .78),
        shape: shape,
        clipBehavior: clipBehavior,
        child: child,
      ),
    ),
  );
}
