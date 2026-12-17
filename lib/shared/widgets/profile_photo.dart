import 'package:flutter/material.dart';
import '../theme/efata_palette.dart';

/// A circular photo that distinguishes loading, no photo, and a failed load.
class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({super.key, this.url, this.imageProvider, this.size = 84});

  final String? url;
  final ImageProvider? imageProvider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final source = url?.trim() ?? '';
    final provider =
        imageProvider ?? (source.isEmpty ? null : NetworkImage(source));
    final fallback = ColoredBox(
      color: const Color(0xFFF2F4F5),
      child: Icon(
        Icons.person_outline,
        color: const Color(0xFF66727A),
        size: size * .45,
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: EfataPalette.brandBorder, width: 1),
        ),
        child: ClipOval(
          child: provider == null
              ? fallback
              : Image(
                  image: provider,
                  fit: BoxFit.cover,
                  semanticLabel: 'Profile photo',
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) =>
                          wasSynchronouslyLoaded || frame != null
                          ? child
                          : const _PhotoLoading(),
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

class _PhotoLoading extends StatelessWidget {
  const _PhotoLoading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading profile photo',
      child: MediaQuery.disableAnimationsOf(context)
          ? const ColoredBox(color: Color(0xFFF2F4F5))
          : const _PhotoWave(),
    );
  }
}

class _PhotoWave extends StatefulWidget {
  const _PhotoWave();

  @override
  State<_PhotoWave> createState() => _PhotoWaveState();
}

class _PhotoWaveState extends State<_PhotoWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _wave,
      builder: (_, _) {
        final x = -2.4 + _wave.value * 4.8;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(x - 1, -.25),
              end: Alignment(x + 1, .25),
              colors: const [
                Color(0xFFE8ECEE),
                Color(0xFFF9FAFB),
                Color(0xFFE8ECEE),
              ],
            ),
          ),
        );
      },
    );
  }
}
