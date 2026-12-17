import 'package:flutter/material.dart';

/// Original Efata wordmark and encircling road, shared by authentication screens.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.width = 220});
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Efata',
    image: true,
    child: SizedBox(
      width: width,
      height: width * .56,
      child: ClipRect(
        child: OverflowBox(
          maxHeight: width,
          child: Image.asset(
            'assets/brand/efata-logo.png',
            width: width,
            height: width,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}
