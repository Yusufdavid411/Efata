import 'package:flutter/material.dart';

/// Shared brand, status, surface, and illustration colors.
abstract final class EfataPalette {
  static const brandAccent = Color(
    int.fromEnvironment('EFATA_ACCENT_ARGB', defaultValue: 0xFF124B40),
  );

  static const successSwatch = Colors.green;
  static const warningSwatch = Colors.orange;
  static const errorSwatch = Colors.red;

  static const white = Colors.white;
  static const canvas = Color(0xFFF6F8F7);
  static const surface = white;
  static const brandSoft = Color(0xFFE8F1EE);
  static const brandBorder = Color(0xFFD6E4DF);
  static const black = Colors.black;
  static const whiteMuted = Colors.white70;
  static const transparent = Colors.transparent;

  static const shadowLight = Color(0x140F172A);
  static const shadowSoft = Color(0x260F172A);
  static const shadowMedium = Color(0x330F172A);
  static const shadowStrong = Color(0x400F172A);
  static const teal = Color(0xFF08766C);
  static const ink = Color(0xFF0F172A);
  static const darkBackground = Color(0xFF13161B);
  static const tealDark = Color(0xFF134E4A);
  static const greenBlack = Color(0xFF142520);
  static const greenDark = Color(0xFF14532D);
  static const successText = Color(0xFF166534);
  static const success = Color(0xFF16A34A);
  static const darkSurface = Color(0xFF191D24);
  static const mapMarkerBlue = Color(0xFF1A73E8);
  static const blueGrayDark = Color(0xFF21343A);
  static const info = Color(0xFF2563EB);
  static const inkMuted = Color(0xFF334155);
  static const textSecondary = Color(0xFF475569);
  static const vehicleBlue = Color(0xFF48749D);
  static const textSubtle = Color(0xFF64748B);
  static const vehicleBlueGray = Color(0xFF65848C);
  static const violet = Color(0xFF7C3AED);
  static const errorDark = Color(0xFF7F1D1D);
  static const greenPale = Color(0xFF86EFAC);
  static const warningText = Color(0xFF92400E);
  static const muted = Color(0xFF94A3B8);
  static const errorText = Color(0xFF991B1B);
  static const tealPale = Color(0xFF99F6E4);
  static const mint = Color(0xFFA7F3D0);
  static const vehicleBrown = Color(0xFFB76525);
  static const errorStrong = Color(0xFFB91C1C);
  static const greenLight = Color(0xFFBBF7D0);
  static const vehicleGlass = Color(0xFFBCE8E4);
  static const outlineStrong = Color(0xFFCBD5E1);
  static const tealContainer = Color(0xFFCCFBF1);
  static const warning = Color(0xFFD97706);
  static const error = Color(0xFFDC2626);
  static const successContainer = Color(0xFFDCFCE7);
  static const mintContainer = Color(0xFFDDFCF3);
  static const outline = Color(0xFFE2E8F0);
  static const borderNeutral = Color(0xFFE5E7EB);
  static const orange = Color(0xFFEA580C);
  static const infoSurface = Color(0xFFEFF6FF);
  static const mintSurface = Color(0xFFEFFDF6);
  static const successSurface = Color(0xFFF0FDF4);
  static const tealSurface = Color(0xFFF0FDFA);
  static const surfaceMuted = Color(0xFFF1F5F9);
  static const surfaceCool = Color(0xFFF5F7FB);
  static const surfaceBlueGray = Color(0xFFF6F8FC);
  static const lightBackground = canvas;
  static const surfaceSoft = Color(0xFFF8FAFC);
  static const surfaceBright = Color(0xFFFAFBFC);
  static const errorLight = Color(0xFFFCA5A5);
  static const warningContainer = Color(0xFFFDE68A);
  static const errorContainerStrong = Color(0xFFFECACA);
  static const errorContainer = Color(0xFFFEE2E2);
  static const errorSurface = Color(0xFFFEF2F2);
  static const pinkErrorSurface = Color(0xFFFFEBEE);
  static const roseErrorSurface = Color(0xFFFFF1F2);
  static const orangeSurface = Color(0xFFFFF7ED);
  static const warningSurface = Color(0xFFFFFBEB);
}
