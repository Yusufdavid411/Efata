import 'package:flutter/material.dart';
import 'widgets/verified_badge.dart';

class VehicleInspectionScreen extends StatefulWidget {
  const VehicleInspectionScreen({
    super.key,
    required this.uploadPhoto,
    this.initial,
    required this.initialProfile,
    required this.onSubmit,
  });

  final Future<String?> Function() uploadPhoto;
  final Map<String, dynamic>? initial;
  final Map<String, dynamic> initialProfile;
  final Future<void> Function(Map<String, dynamic>) onSubmit;

  @override
  State<VehicleInspectionScreen> createState() =>
      _VehicleInspectionScreenState();
}

class _VehicleInspectionScreenState extends State<VehicleInspectionScreen> {
  static const fields = {
    'vin': 'Vehicle identification number (VIN)',
    'make': 'Vehicle brand',
    'model': 'Model',
    'year': 'Model year',
    'odometer': 'Odometer reading',
    'exteriorColour': 'Exterior colour',
    'interiorColour': 'Interior colour',
    'seatingCapacity': 'Seating capacity',
    'ownerName': 'Registered vehicle owner',
    'loadCapacityKg': 'Rated payload (kg)',
  };
  static const angles = {
    'front': 'Front',
    'rear': 'Rear',
    'left': 'Left side',
    'right': 'Right side',
    'cab': 'Cab interior',
  };

  late final plate = TextEditingController(
    text: widget.initialProfile['plateNumber'] as String?,
  );
  late String vehicleType =
      widget.initialProfile['vehicleType'] as String? ?? 'Truck';
  late String? licence = widget.initialProfile['licenseUrl'] as String?;
  late String? vehiclePhoto =
      widget.initialProfile['vehiclePhotoUrl'] as String?;
  bool saving = false;
  String get service => vehicleType == 'Car' ? 'rides' : 'send';

  bool get motorcycle => vehicleType == 'Motorcycle';
  Map<String, String> get requiredAngles => {
    for (final angle in angles.entries)
      if (!motorcycle || angle.key != 'cab') angle.key: angle.value,
  };

  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final key in fields.keys)
      key: TextEditingController(text: widget.initial?[key]?.toString()),
  };
  late final photos = Map<String, String>.from(
    widget.initial?['photos'] as Map? ?? const {},
  );
  late String unit = widget.initial?['odometerUnit'] as String? ?? 'km';
  late bool acknowledged = widget.initial?['acknowledged'] == true;
  late DateTime? registration = dateFrom('registrationExpires');
  late DateTime? roadworthiness = dateFrom('roadworthinessExpires');
  String? uploading;
  String? error;

  DateTime? dateFrom(String key) =>
      DateTime.tryParse(widget.initial?[key]?.toString() ?? '');

  @override
  void dispose() {
    plate.dispose();
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> pickDate(bool certificate) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 20),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (certificate) {
        roadworthiness = picked;
      } else {
        registration = picked;
      }
    });
  }

  Future<void> addPhoto(String angle) async {
    setState(() => uploading = angle);
    try {
      final url = await widget.uploadPhoto();
      if (!mounted || url == null) return;
      setState(() {
        if (angle == 'licence') {
          licence = url;
          error = null;
        } else if (angle == 'vehicle') {
          vehiclePhoto = url;
          error = null;
        } else if (photos.entries.any(
          (entry) => entry.key != angle && entry.value == url,
        )) {
          error = 'Use a separate photo for each angle.';
        } else {
          photos[angle] = url;
          error = null;
        }
      });
    } catch (_) {
      if (mounted)
        setState(() => error = 'Could not upload the photo. Try again.');
    } finally {
      if (mounted) setState(() => uploading = null);
    }
  }

  String dateValue(DateTime date) => date.toIso8601String().split('T').first;

  bool shown(String key) => switch (key) {
    'interiorColour' || 'seatingCapacity' => !motorcycle,
    'loadCapacityKg' => !motorcycle && vehicleType != 'Car',
    _ => true,
  };

  String? validate(String key, String? value) {
    final text = value?.trim() ?? '';
    const optional = {
      'exteriorColour',
      'interiorColour',
      'seatingCapacity',
      'ownerName',
      'loadCapacityKg',
    };
    if (text.isEmpty) return optional.contains(key) ? null : 'Required';
    final number = int.tryParse(text);
    return switch (key) {
      'vin'
          when !RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(text.toUpperCase()) =>
        'Enter the 17-character VIN.',
      'year'
          when number == null ||
              number < 1900 ||
              number > DateTime.now().year + 1 =>
        'Enter a valid model year.',
      'odometer'
          when number == null || number < 0 || number > 9007199254740991 =>
        'Enter a valid whole number.',
      'seatingCapacity' when number == null || number < 1 || number > 100 =>
        'Enter a seating capacity from 1 to 100.',
      'loadCapacityKg' when number == null || number < 1 || number > 200000 =>
        'Enter a valid payload in kg.',
      _ => null,
    };
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    final today = DateUtils.dateOnly(DateTime.now());
    if (registration == null ||
        registration!.isBefore(today) ||
        roadworthiness == null ||
        roadworthiness!.isBefore(today) ||
        licence == null ||
        vehiclePhoto == null ||
        !requiredAngles.keys.every(photos.containsKey) ||
        !acknowledged) {
      setState(
        () => error =
            'Add your licence, a vehicle photo, current document expiry dates, the required angle photos and your acknowledgement.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSubmit({
        'vehicleType': vehicleType,
        'plateNumber': plate.text.trim().toUpperCase(),
        'licenseUrl': licence!,
        'vehiclePhotoUrl': vehiclePhoto!,
        'inspection': <String, dynamic>{
          'vin': controllers['vin']!.text.trim().toUpperCase(),
          'make': controllers['make']!.text.trim(),
          'model': controllers['model']!.text.trim(),
          'year': int.parse(controllers['year']!.text.trim()),
          'odometer': int.parse(controllers['odometer']!.text.trim()),
          'odometerUnit': unit,
          'registrationExpires': dateValue(registration!),
          'roadworthinessExpires': dateValue(roadworthiness!),
          'photos': {for (final key in requiredAngles.keys) key: photos[key]!},
          'acknowledged': true,
          for (final key in ['exteriorColour', 'interiorColour', 'ownerName'])
            if (shown(key) && controllers[key]!.text.trim().isNotEmpty)
              key: controllers[key]!.text.trim(),
          for (final key in ['seatingCapacity', 'loadCapacityKg'])
            if (shown(key) && controllers[key]!.text.trim().isNotEmpty)
              key: int.parse(controllers[key]!.text.trim()),
        },
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted)
        setState(() {
          saving = false;
          error =
              'Could not submit your inspection. Confirm your driver name and phone are saved and try again.';
        });
    }
  }

  Widget section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Vehicle inspection')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            section('Driver licence', [
              OutlinedButton.icon(
                onPressed:
                    saving ||
                        uploading != null ||
                        widget.initialProfile['verificationStatus'] ==
                            'approved'
                    ? null
                    : () => addPhoto('licence'),
                icon: const Icon(Icons.badge_outlined),
                label: Text(
                  licence == null
                      ? 'Upload driver licence'
                      : 'Replace driver licence',
                ),
              ),
              if (widget.initialProfile['licenseReviewStatus'] == 'verified' &&
                  licence != null &&
                  licence == widget.initialProfile['licenseUrl'])
                const Align(
                  alignment: Alignment.centerLeft,
                  child: VerifiedBadge(label: 'Licence verified'),
                ),
            ]),
            const SizedBox(height: 16),
            section('Vehicle and documents', [
              DropdownButtonFormField<String>(
                initialValue: service,
                decoration: const InputDecoration(
                  labelText: 'Service you want to provide',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'rides',
                    child: Text('Rides · passenger cars'),
                  ),
                  DropdownMenuItem(
                    value: 'send',
                    child: Text('Send · dispatch, goods and bus hire'),
                  ),
                ],
                onChanged: saving
                    ? null
                    : (value) => setState(
                        () => vehicleType = value == 'rides'
                            ? 'Car'
                            : 'Motorcycle',
                      ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Efata Executive is assigned by Admin. Interstate Travel and Cargo are managed through approved transport companies and parks.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(vehicleType),
                initialValue: vehicleType,
                decoration: const InputDecoration(labelText: 'Vehicle type'),
                items: [
                  for (final type
                      in (service == 'rides'
                          ? ['Car']
                          : [
                              'Motorcycle',
                              'Truck',
                              'Tipper',
                              'Petrol Tanker',
                              'Van',
                              'Pickup',
                              'Bus',
                            ]))
                    DropdownMenuItem(value: type, child: Text(type)),
                ],
                onChanged: saving
                    ? null
                    : (type) => setState(() => vehicleType = type!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: plate,
                decoration: const InputDecoration(
                  labelText: 'Vehicle plate number',
                ),
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'Required' : null,
              ),
              const Text('Use the VIN and details on your vehicle documents.'),
              for (final field in fields.entries.where(
                (field) => shown(field.key),
              ))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextFormField(
                    controller: controllers[field.key],
                    decoration: InputDecoration(labelText: field.value),
                    maxLength: field.key == 'vin' ? 17 : 80,
                    keyboardType:
                        [
                          'year',
                          'odometer',
                          'seatingCapacity',
                          'loadCapacityKg',
                        ].contains(field.key)
                        ? TextInputType.number
                        : TextInputType.text,
                    validator: (value) => validate(field.key, value),
                  ),
                ),
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Odometer unit'),
                items: const [
                  DropdownMenuItem(value: 'km', child: Text('Kilometres')),
                  DropdownMenuItem(value: 'mi', child: Text('Miles')),
                ],
                onChanged: (value) => setState(() => unit = value!),
              ),
              ListTile(
                title: const Text('Vehicle registration expiry'),
                subtitle: Text(
                  registration == null
                      ? 'Select date'
                      : dateValue(registration!),
                ),
                trailing: const Icon(Icons.event_outlined),
                onTap: () => pickDate(false),
              ),
              ListTile(
                title: const Text('Roadworthiness certificate expiry'),
                subtitle: Text(
                  roadworthiness == null
                      ? 'Select date'
                      : dateValue(roadworthiness!),
                ),
                trailing: const Icon(Icons.event_outlined),
                onTap: () => pickDate(true),
              ),
            ]),
            const SizedBox(height: 16),
            section('Vehicle photos', [
              OutlinedButton.icon(
                onPressed: saving || uploading != null
                    ? null
                    : () => addPhoto('vehicle'),
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(
                  vehiclePhoto == null
                      ? 'Upload vehicle photo'
                      : 'Replace vehicle photo',
                ),
              ),
              for (final angle in requiredAngles.entries)
                ListTile(
                  title: Text(angle.value),
                  subtitle: Text(
                    photos.containsKey(angle.key) ? 'Photo added' : 'Add photo',
                  ),
                  leading: Icon(
                    photos.containsKey(angle.key)
                        ? Icons.check_circle_outline
                        : Icons.add_a_photo_outlined,
                  ),
                  trailing: uploading == angle.key
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: uploading == null && !saving
                      ? () => addPhoto(angle.key)
                      : null,
                ),
            ]),
            const SizedBox(height: 16),
            section('Review and road test', [
              Text(
                motorcycle
                    ? 'The inspector checks the brakes, steering, lights, tyres, mirrors, helmet and road test for your motorcycle.'
                    : 'The inspector checks the body, glass, doors, seat belts, safety equipment, lights, fluids, brakes, tyres and road test.',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: acknowledged,
                onChanged: (value) =>
                    setState(() => acknowledged = value ?? false),
                title: const Text(
                  'I confirm these details and photos are for the vehicle I will use.',
                ),
              ),
            ]),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: uploading == null && !saving ? save : null,
              child: Text(saving ? 'Submitting…' : 'Ready for inspection'),
            ),
          ],
        ),
      ),
    ),
  );
}
