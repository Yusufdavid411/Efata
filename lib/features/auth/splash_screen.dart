import 'dart:async';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'login_screen.dart';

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
      backgroundColor: EfataPalette.surfaceCool,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: EfataPalette.brandAccent,
                borderRadius: BorderRadius.all(Radius.circular(24)),
              ),
              child: SizedBox(
                width: 88,
                height: 88,
                child: Icon(
                  Icons.local_shipping_rounded,
                  size: 46,
                  color: EfataPalette.white,
                ),
              ),
            ),
            SizedBox(height: 22),
            Text(
              'EFATA',
              style: TextStyle(
                color: EfataPalette.ink,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 0,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Move goods with confidence',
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
