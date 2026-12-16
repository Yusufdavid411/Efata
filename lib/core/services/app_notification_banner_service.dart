import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';

enum AppToastType { success, error, info }

class AppNotificationBannerService {
  AppNotificationBannerService._();

  static final navigatorKey = GlobalKey<NavigatorState>();

  static OverlayEntry? _currentEntry;
  static Timer? _hideTimer;

  static void show({
    required String title,
    required String body,
    IconData icon = Icons.notifications_active_outlined,
    AppToastType type = AppToastType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) return;

    _hideTimer?.cancel();
    _currentEntry?.remove();

    _currentEntry = OverlayEntry(
      builder: (context) {
        final style = _ToastStyle.forType(type);
        return Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => hide(),
            child: SafeArea(
              minimum: const EdgeInsets.all(18),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: -28, end: 0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, offsetY, child) {
                  return Transform.translate(
                    offset: Offset(0, offsetY),
                    child: AnimatedOpacity(
                      opacity: 1,
                      duration: const Duration(milliseconds: 160),
                      child: child,
                    ),
                  );
                },
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Material(
                    color: EfataPalette.transparent,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: style.background,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: style.border),
                          boxShadow: const [
                            BoxShadow(
                              color: EfataPalette.shadowStrong,
                              blurRadius: 26,
                              offset: Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: style.iconBackground,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(icon, color: style.iconColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: style.titleColor,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  if (body.trim().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      body,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: style.bodyColor,
                                        height: 1.3,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_currentEntry!);
    _hideTimer = Timer(duration, hide);
  }

  static void success(String message, {String title = 'Success'}) {
    show(
      title: title,
      body: message,
      icon: Icons.check_circle_rounded,
      type: AppToastType.success,
    );
  }

  static void error(String message, {String title = 'Something went wrong'}) {
    show(
      title: title,
      body: message,
      icon: Icons.error_rounded,
      type: AppToastType.error,
    );
  }

  static void comingSoon(String feature, {required IconData icon}) {
    info('$feature coming soon.', title: 'Coming soon', icon: icon);
  }

  static void info(
    String message, {
    String title = 'EFATA',
    IconData icon = Icons.notifications_active_outlined,
  }) {
    show(title: title, body: message, icon: icon);
  }

  static void hide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    _currentEntry?.remove();
    _currentEntry = null;
  }
}

class _ToastStyle {
  const _ToastStyle({
    required this.background,
    required this.border,
    required this.iconBackground,
    required this.iconColor,
    required this.titleColor,
    required this.bodyColor,
  });

  final Color background;
  final Color border;
  final Color iconBackground;
  final Color iconColor;
  final Color titleColor;
  final Color bodyColor;

  static _ToastStyle forType(AppToastType type) {
    switch (type) {
      case AppToastType.success:
        return const _ToastStyle(
          background: EfataPalette.successSurface,
          border: EfataPalette.greenPale,
          iconBackground: EfataPalette.successContainer,
          iconColor: EfataPalette.success,
          titleColor: EfataPalette.greenDark,
          bodyColor: EfataPalette.successText,
        );
      case AppToastType.error:
        return const _ToastStyle(
          background: EfataPalette.errorSurface,
          border: EfataPalette.errorLight,
          iconBackground: EfataPalette.errorContainer,
          iconColor: EfataPalette.error,
          titleColor: EfataPalette.errorDark,
          bodyColor: EfataPalette.errorText,
        );
      case AppToastType.info:
        return const _ToastStyle(
          background: EfataPalette.tealSurface,
          border: EfataPalette.tealPale,
          iconBackground: EfataPalette.tealContainer,
          iconColor: EfataPalette.brandAccent,
          titleColor: EfataPalette.tealDark,
          bodyColor: EfataPalette.brandAccent,
        );
    }
  }
}
