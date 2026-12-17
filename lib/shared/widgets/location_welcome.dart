import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/services/location_service.dart';

class LocationWelcome {
  static Future<void> showIfNeeded(BuildContext context) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      if (enabled &&
          [
            LocationPermission.always,
            LocationPermission.whileInUse,
          ].contains(permission))
        return;
    } catch (_) {}
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.near_me_outlined, size: 42),
        title: const Text('Find your way with Efata'),
        content: const Text(
          'Turn on location to find nearby drivers and parks, set your pickup and follow trips on the map. You can choose locations manually if you prefer.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              LocationService.deferAutomaticRequests = true;
              Navigator.pop(dialog);
            },
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () async {
              LocationService.deferAutomaticRequests = false;
              final access = await LocationService.requestLocationAccess();
              if (access == LocationAccessStatus.serviceDisabled)
                await LocationService.openLocationSettings();
              if (access == LocationAccessStatus.deniedForever)
                await LocationService.openAppSettings();
              if (dialog.mounted) Navigator.pop(dialog);
            },
            child: const Text('Turn on location'),
          ),
        ],
      ),
    );
  }
}
