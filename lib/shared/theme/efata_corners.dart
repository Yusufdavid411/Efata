import 'package:flutter/material.dart';

abstract final class EfataCorners {
  static const control = BorderRadius.all(Radius.circular(14));
  static const card = BorderRadius.all(Radius.circular(20));
  static const sheet = BorderRadius.vertical(top: Radius.circular(24));
}
