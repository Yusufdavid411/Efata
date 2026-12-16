import 'package:flutter/material.dart';

/// Shared entry transition for ride, delivery, and job detail surfaces.
///
/// Keeps the dashboard visible beneath the incoming route during the first
/// part of the transition, while the detail surface glides in from the right.
class EfataMotionRoute<T> extends PageRouteBuilder<T> {
  EfataMotionRoute({required WidgetBuilder builder, RouteSettings? settings})
    : super(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(.07, 0),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      );
}
