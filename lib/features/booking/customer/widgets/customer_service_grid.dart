import 'package:flutter/material.dart';
import '../../../../shared/widgets/frosted_surface.dart';

import '../../../../shared/theme/efata_corners.dart';
import '../../../../shared/theme/efata_palette.dart';
import '../../../../shared/theme/efata_spacing.dart';

/// Passenger service shortcuts grouped by what the customer wants to do.
class CustomerServiceGrid extends StatelessWidget {
  const CustomerServiceGrid({
    super.key,
    required this.sendGoods,
    this.mapMode = false,
    required this.openTravel,
    required this.openCargo,
    required this.openRide,
    required this.openDispatch,
    required this.openExecutive,
    required this.openExecutiveBus,
  });

  final VoidCallback sendGoods;
  final bool mapMode;
  final VoidCallback openTravel;
  final VoidCallback openCargo;
  final VoidCallback openRide;
  final VoidCallback openDispatch;
  final VoidCallback openExecutive;
  final VoidCallback openExecutiveBus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge!.copyWith(
      color: mapMode ? Colors.white : EfataPalette.ink,
      fontWeight: FontWeight.w800,
      height: 1.2,
      shadows: mapMode
          ? const [
              Shadow(
                color: Color(0x66000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ]
          : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ServiceGroup(
          title: 'RIDES',
          services: [
            ('Ride', '', Icons.local_taxi_outlined, openRide),
            (
              'Efata Executive',
              '',
              Icons.directions_car_filled_outlined,
              openExecutive,
            ),
          ],
          mapMode: mapMode,
          labelStyle: labelStyle,
        ),
        const SizedBox(height: EfataSpacing.large),
        _ServiceGroup(
          title: 'SEND',
          services: [
            ('Dispatch Ride', '', Icons.two_wheeler_rounded, openDispatch),
            (
              'Send Goods',
              'Loads & moves',
              Icons.local_shipping_outlined,
              sendGoods,
            ),
            (
              'Executive Bus Hire',
              'Group trips',
              Icons.airport_shuttle_outlined,
              openExecutiveBus,
            ),
          ],
          mapMode: mapMode,
          labelStyle: labelStyle,
        ),
        const SizedBox(height: EfataSpacing.large),
        _ServiceGroup(
          title: 'TRAVEL',
          services: [
            (
              'Interstate Travel',
              '',
              Icons.directions_bus_outlined,
              openTravel,
            ),
            ('Interstate Cargo', '', Icons.inventory_2_outlined, openCargo),
          ],
          mapMode: mapMode,
          labelStyle: labelStyle,
        ),
      ],
    );
  }
}

class _ServiceGroup extends StatelessWidget {
  const _ServiceGroup({
    required this.title,
    required this.mapMode,
    required this.services,
    required this.labelStyle,
  });

  final String title;
  final bool mapMode;
  final List<(String, String, IconData, VoidCallback)> services;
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
            color: mapMode ? Colors.white : EfataPalette.ink,
            fontWeight: FontWeight.w900,
            fontSize: 16,
            letterSpacing: .65,
          ),
        ),
        const SizedBox(height: EfataSpacing.medium),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = constraints.maxWidth / scale < 175
                ? 1
                : constraints.maxWidth / scale < 270
                ? 2
                : services.length;
            const gap = 10.0;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Column(
              children: [
                for (var start = 0; start < services.length; start += columns)
                  Padding(
                    padding: EdgeInsets.only(top: start == 0 ? 0 : gap),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < columns; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            Expanded(
                              child: start + i >= services.length
                                  ? const SizedBox.shrink()
                                  : _tile(context, services[start + i], width),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    (String, String, IconData, VoidCallback) item,
    double width,
  ) {
    final (label, hint, icon, onTap) = item;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: services.length == 2 ? 94 : width.clamp(96.0, 116.0),
      ),
      child: FrostedSurface(
        color: mapMode ? const Color(0x88FFFFFF) : const Color(0xFFF1F5F4),
        shape: RoundedRectangleBorder(
          borderRadius: EfataCorners.card,
          side: BorderSide(
            width: 1,
            color: mapMode
                ? Colors.white.withValues(alpha: .55)
                : const Color(0xFFE5ECEA),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/vehicles/side/${switch (label) {
                    'Ride' => 'standard',
                    'Efata Executive' => 'executive',
                    'Dispatch Ride' => 'dispatch',
                    'Send Goods' => 'goods',
                    'Executive Bus Hire' => 'bus_hire',
                    'Interstate Travel' => 'travel',
                    _ => 'cargo',
                  }}.png',
                  width: (width - 12).clamp(76.0, 150.0),
                  height: label == 'Dispatch Ride' ? 64 : 60,
                  fit: BoxFit.contain,
                  cacheWidth: 512,
                  excludeFromSemantics: true,
                ),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center, style: labelStyle),
                if (hint.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: mapMode
                          ? Colors.white.withValues(alpha: .9)
                          : EfataPalette.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
