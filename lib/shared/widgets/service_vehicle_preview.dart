import 'package:flutter/material.dart';

/// A consistent front, side and rear illustration preview for service details.
class ServiceVehiclePreview extends StatefulWidget {
  const ServiceVehiclePreview({super.key, required this.service});
  final String service;
  @override
  State<ServiceVehiclePreview> createState() => _ServiceVehiclePreviewState();
}

class _ServiceVehiclePreviewState extends State<ServiceVehiclePreview> {
  static const views = ['front', 'side', 'rear'];
  int index = 0;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Image.asset(
            'assets/vehicles/${views[index]}/${widget.service}.png',
            key: ValueKey('${widget.service}:$index'),
            height: 105,
            fit: BoxFit.contain,
            cacheWidth: 512,
            semanticLabel: '${views[index]} vehicle view',
          ),
        ),
      ),
      IconButton(
        tooltip: 'View vehicle from another angle',
        onPressed: () => setState(() => index = (index + 1) % views.length),
        icon: const Icon(Icons.threesixty_rounded),
      ),
    ],
  );
}
