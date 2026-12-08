import 'package:flutter/material.dart';
import 'package:logistics_app/core/services/app_notification_banner_service.dart';

class AIFloatingButton extends StatefulWidget {
  const AIFloatingButton({super.key});

  @override
  State<AIFloatingButton> createState() => _AIFloatingButtonState();
}

class _AIFloatingButtonState extends State<AIFloatingButton> {
  static const double _size = 60;
  static const double _inset = 16;
  Offset? _position;

  void _openAssistant() {
    AppNotificationBannerService.info(
      'AI assistant coming soon.',
      title: 'Coming soon',
      icon: Icons.smart_toy_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxX = (constraints.maxWidth - _size - _inset)
              .clamp(0.0, double.infinity)
              .toDouble();
          final maxY = (constraints.maxHeight - _size - _inset)
              .clamp(0.0, double.infinity)
              .toDouble();

          Offset clamp(Offset point) => Offset(
            point.dx.clamp(0.0, maxX).toDouble(),
            point.dy.clamp(0.0, maxY).toDouble(),
          );

          final position = clamp(_position ?? Offset(maxX, maxY));
          return Stack(
            children: [
              Positioned(
                left: position.dx,
                top: position.dy,
                child: GestureDetector(
                  onPanUpdate: (details) => setState(
                    () => _position = clamp(position + details.delta),
                  ),
                  child: FloatingActionButton(
                    heroTag: null,
                    tooltip: 'Efata assistant',
                    onPressed: _openAssistant,
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    elevation: 6,
                    shape: const CircleBorder(),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.alphaBlend(
                              colors.onPrimary.withValues(alpha: 0.22),
                              colors.primary,
                            ),
                            colors.primary,
                            Color.alphaBlend(
                              colors.shadow.withValues(alpha: 0.24),
                              colors.primary,
                            ),
                          ],
                        ),
                      ),
                      child: const Icon(Icons.smart_toy_rounded, size: 30),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
