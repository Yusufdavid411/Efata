import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/services/app_notification_banner_service.dart';
import '../../../../shared/theme/efata_corners.dart';
import '../../../../shared/theme/efata_palette.dart';
import '../../../../shared/theme/efata_spacing.dart';

/// Passenger service shortcuts grouped by what the customer wants to do.
class CustomerServiceGrid extends StatelessWidget {
  const CustomerServiceGrid({
    super.key,
    required this.sendGoods,
    required this.schedulePickup,
    required this.openTravel,
    required this.openCargo,
    this.openRide,
    this.scheduleRide,
    this.openExecutive,
  });

  final VoidCallback sendGoods;
  final VoidCallback schedulePickup;
  final VoidCallback openTravel;
  final VoidCallback openCargo;
  final VoidCallback? openRide;
  final VoidCallback? scheduleRide;
  final VoidCallback? openExecutive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge!.copyWith(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ServiceGroup(
          title: 'RIDES',
          services: [
            ('Dispatch Ride', Icons.local_taxi_outlined, openRide),
            ('Efata Executive', Icons.directions_car_filled_outlined, openExecutive),
          ],
          labelStyle: labelStyle,
        ),
        const SizedBox(height: EfataSpacing.large),
        _ServiceGroup(
          title: 'SEND',
          services: [('Send Goods', Icons.local_shipping_outlined, sendGoods)],
          labelStyle: labelStyle,
        ),
        const SizedBox(height: EfataSpacing.large),
        _ServiceGroup(
          title: 'TRAVEL',
          services: [
            ('Interstate Travel', Icons.directions_bus_outlined, openTravel),
            ('Interstate Cargo', Icons.inventory_2_outlined, openCargo),
            ('Executive Bus Hire', Icons.airport_shuttle_outlined, null),
          ],
          labelStyle: labelStyle,
        ),
      ],
    );
  }
}

class _ServiceGroup extends StatelessWidget {
  const _ServiceGroup({
    required this.title,
    required this.services,
    required this.labelStyle,
  });

  final String title;
  final List<(String, IconData, VoidCallback?)> services;
  final TextStyle labelStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
          ),
        ),
        const SizedBox(height: EfataSpacing.medium),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = constraints.maxWidth < 300 || scale > 1.8 ? 2 : 3;
            const gap = EfataSpacing.medium;
            final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
            var height = 112.0;
            for (final (label, _, _) in services) {
              final painter = TextPainter(
                text: TextSpan(text: label, style: labelStyle),
                textScaler: MediaQuery.textScalerOf(context),
                textDirection: Directionality.of(context),
              )..layout(maxWidth: width - EfataSpacing.regular);
              height = height > painter.height + 68 ? height : painter.height + 68;
              painter.dispose();
            }
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (label, icon, onTap) in services)
                  _ServiceTile(
                    width: width,
                    height: height,
                    label: label,
                    icon: icon,
                    labelStyle: labelStyle,
                    onTap: onTap ?? () => AppNotificationBannerService.comingSoon(label, icon: icon),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.width,
    required this.height,
    required this.label,
    required this.icon,
    required this.labelStyle,
    required this.onTap,
  });

  final double width;
  final double height;
  final String label;
  final IconData icon;
  final TextStyle labelStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: ClipRRect(
      borderRadius: EfataCorners.card,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Material(
          color: EfataPalette.white.withValues(alpha: .9),
          shape: RoundedRectangleBorder(
            borderRadius: EfataCorners.card,
            side: BorderSide(color: EfataPalette.white.withValues(alpha: .95)),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: EfataCorners.card,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: EfataSpacing.small, vertical: EfataSpacing.medium),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: EfataPalette.brandSoft, borderRadius: EfataCorners.control),
                    alignment: Alignment.center,
                    child: Icon(icon, color: EfataPalette.brandAccent, size: 24),
                  ),
                  const SizedBox(height: EfataSpacing.small),
                  Text(label, textAlign: TextAlign.center, style: labelStyle),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
