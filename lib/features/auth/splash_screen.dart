import 'dart:async';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'login_screen.dart';
import '../../shared/widgets/brand_logo.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _loginTimer;

  @override
  void initState() {
    super.initState();
    _loginTimer = Timer(const Duration(seconds: 2), checkLogin);
  }

  void checkLogin() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  void dispose() {
    _loginTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF8FAF7),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BrandLogo(width: 260),
            SizedBox(height: 8),
            Text(
              'Every journey. Every delivery.',
              style: TextStyle(color: EfataPalette.textSubtle, fontSize: 14),
            ),
            SizedBox(height: 30),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ],
        ),
      ),
    );
  }
}
