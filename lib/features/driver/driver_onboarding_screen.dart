import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../core/models/efata_api_models.dart';
import '../../core/services/efata_api_client.dart';
import 'driver_home_screen.dart';
import 'widgets/verified_badge.dart';
import 'vehicle_inspection_screen.dart';

Map<String, List<String>>? _countryStates;
Future<Map<String, List<String>>> _readCountryStates() async {
  if (_countryStates != null) return _countryStates!;
  final data =
      jsonDecode(await rootBundle.loadString('assets/data/country_states.json'))
          as Map<String, dynamic>;
  return _countryStates = data.map(
    (key, value) => MapEntry(key, List<String>.from(value as List)),
  );
}

class DriverOnboardingScreen extends StatefulWidget {
  const DriverOnboardingScreen({
    super.key,
    this.returnToProfile = false,
    this.readAccount,
  });

  final bool returnToProfile;
  final Future<EfataAccount> Function()? readAccount;

  @override
  State<DriverOnboardingScreen> createState() => _DriverOnboardingScreenState();
}

class _DriverOnboardingScreenState extends State<DriverOnboardingScreen> {
  final api = EfataApiClient.instance;
  late Future<EfataAccount> account = _readAccount();

  Future<EfataAccount> _readAccount() =>
      widget.readAccount?.call() ?? api.getMe();

  Future<String?> _uploadPhoto() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      imageQuality: 85,
    );
    if (image == null) return null;
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('https://api.cloudinary.com/v1_1/dk21bi5fg/image/upload'),
          )
          ..fields['upload_preset'] = 'profile_upload'
          ..files.add(await http.MultipartFile.fromPath('file', image.path));
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Photo upload failed');
    }
    final url = (jsonDecode(response.body) as Map)['secure_url'] as String?;
    if (url == null || url.isEmpty) throw StateError('Photo URL missing');
    return url;
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() => account = _readAccount());
  }

  Widget _step(
    String title,
    String status,
    IconData icon,
    Widget page, {
    bool verified = false,
    bool licenceVerified = false,
  }) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    leading: Icon(icon),
    title: Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title),
        if (verified)
          const VerifiedBadge()
        else if (licenceVerified)
          const VerifiedBadge(label: 'Licence verified'),
      ],
    ),
    subtitle: Text(status),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: () => _open(page),
  );

  Widget _info(String title, String description) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [Text(description)],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Driver setup'),
      leading: BackButton(
        onPressed: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const DriverHomeScreen()),
            );
          }
        },
      ),
    ),
    body: FutureBuilder<EfataAccount>(
      future: account,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: FilledButton.tonal(
              onPressed: () => setState(() => account = _readAccount()),
              child: const Text('Retry driver setup'),
            ),
          );
        }
        final driver = snapshot.data;
        if (driver == null)
          return const Center(child: CircularProgressIndicator());
        final profile = driver.driverProfile ?? {};
        final inspectionStatus = switch (profile['verificationStatus']) {
          'approved' => 'Approved by Efata',
          'rejected' => 'Changes requested',
          'suspended' => 'Suspended',
          'pending' when profile['inspectionRevision'] != null =>
            'Submitted · under review',
          _ => 'Add your licence, vehicle documents and photos',
        };
        final detailsSaved =
            driver.displayName.trim().isNotEmpty &&
            profile['operatingCountry'] != null &&
            profile['operatingRegion'] != null;
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Driver verification',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Complete each step separately. Efata reviews your vehicle evidence before approving it.',
              ),
              if (profile['verificationNotes']?.toString().trim().isNotEmpty ==
                      true &&
                  profile['verificationStatus'] != 'approved')
                Container(
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Correction needed\n${profile['verificationNotes']}',
                    style: TextStyle(
                      color: Colors.red.shade900,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              _step(
                'Driver details',
                detailsSaved
                    ? 'Completed · edit anytime'
                    : 'Name and operating location',
                Icons.person_outline,
                _DriverFields(
                  title: 'Driver details',
                  fields: {
                    'name': ('Full name', driver.displayName),
                    'operatingCountry': (
                      'Country',
                      profile['operatingCountry']?.toString() ?? 'NG',
                    ),
                    'operatingRegion': (
                      'State or region (e.g. Federal Capital Territory)',
                      profile['operatingRegion']?.toString() ?? '',
                    ),
                  },
                  onSave: (data) => api.updateProfile(data),
                ),
              ),
              _step(
                'Phone verification',
                driver.phone == null
                    ? 'Add your phone number'
                    : 'Number saved · SMS verification unavailable',
                Icons.phone_outlined,
                _DriverFields(
                  title: 'Phone verification',
                  fields: {'phone': ('Phone number', driver.phone ?? '')},
                  note:
                      'Save the number you use for deliveries. SMS verification is unavailable right now.',
                  onSave: (data) => api.updateProfile(data),
                ),
              ),
              _step(
                'Email verification',
                driver.emailVerified ? driver.email : 'Confirmation required',
                Icons.email_outlined,
                _DriverFields(
                  title: 'Email verification',
                  fields: {'email': ('New email address', '')},
                  note:
                      'Current email: ${driver.email}. If you change it, follow the confirmation link from Efata to finish.',
                  button: 'Send confirmation',
                  success: 'Follow the confirmation link sent to your inbox.',
                  onSave: (data) => api.requestEmailChange(data['email']!),
                ),
                verified: driver.emailVerified,
              ),
              _step(
                'Vehicle inspection',
                inspectionStatus,
                Icons.fact_check_outlined,
                VehicleInspectionScreen(
                  initial: (profile['inspectionSubmission'] as Map?)
                      ?.cast<String, dynamic>(),
                  initialProfile: profile,
                  uploadPhoto: _uploadPhoto,
                  onSubmit: (data) async {
                    await api.updateProfile(data);
                  },
                ),
                verified: profile['verificationStatus'] == 'approved',
                licenceVerified: profile['licenseReviewStatus'] == 'verified',
              ),
              _step(
                'NIN verification',
                'Unavailable',
                Icons.badge_outlined,
                _info(
                  'NIN verification',
                  'This step will open when Efata connects its Nigerian identity verification provider.',
                ),
              ),
              _step(
                'Face verification',
                'Unavailable',
                Icons.face_outlined,
                _info(
                  'Face verification',
                  'This step will open when secure video identity verification is available.',
                ),
              ),
              if (!widget.returnToProfile)
                TextButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const DriverHomeScreen()),
                  ),
                  child: const Text('Go to driver dashboard'),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _DriverFields extends StatefulWidget {
  const _DriverFields({
    required this.title,
    required this.fields,
    required this.onSave,
    this.note,
    this.button = 'Save details',
    this.success,
  });

  final String title;
  final Map<String, (String, String)> fields;
  final Future<dynamic> Function(Map<String, String>) onSave;
  final String? note, success;
  final String button;

  @override
  State<_DriverFields> createState() => _DriverFieldsState();
}

class _DriverFieldsState extends State<_DriverFields> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final field in widget.fields.entries)
      field.key: TextEditingController(text: field.value.$2),
  };
  bool saving = false;
  String? error;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final values = controllers.map(
        (key, value) => MapEntry(key, value.text.trim()),
      );
      final country = values['operatingCountry'];
      if (country != null && country.contains('(')) {
        values['operatingCountry'] =
            RegExp(r'\(([A-Z]{2})\)$').firstMatch(country)?.group(1) ?? country;
      }
      await widget.onSave(values);
      if (!mounted) return;
      if (widget.success != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(widget.success!)));
      }
      Navigator.pop(context);
    } catch (failure) {
      if (mounted)
        setState(() {
          saving = false;
          error =
              failure is EfataApiException &&
                  failure.code == 'invalid_operating_region'
              ? 'Enter a two-letter country code and a valid state or region.'
              : 'Could not save this step. Check the details and try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.note != null) ...[
              Text(widget.note!),
              const SizedBox(height: 16),
            ],
            for (final field in widget.fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  enabled: !saving,
                  controller: controllers[field.key],
                  onChanged: (value) {
                    if (field.key == 'operatingCountry' &&
                        controllers.containsKey('operatingRegion')) {
                      final country = RegExp(
                        r'\(([A-Z]{2})\)$',
                      ).firstMatch(value.trim())?.group(1);
                      if (country != null)
                        controllers['operatingCountry']!.text = country;
                      controllers['operatingRegion']!.clear();
                      setState(() {});
                    }
                  },
                  keyboardType: switch (field.key) {
                    'phone' => TextInputType.phone,
                    'email' => TextInputType.emailAddress,
                    _ => TextInputType.text,
                  },
                  decoration: InputDecoration(labelText: field.value.$1),
                  readOnly: field.key == 'operatingRegion' || field.key == 'operatingCountry',
                  onTap: field.key == 'operatingCountry'
                      ? () async {
                          final countries = await _readCountryStates();
                          final countryNames =
                              jsonDecode(
                                    await rootBundle.loadString(
                                      'assets/data/country_names.json',
                                    ),
                                  )
                                  as Map<String, dynamic>;
                          final items =
                              countries.keys
                                  .map(
                                    (code) =>
                                        '${countryNames[code] ?? code} ($code)',
                                  )
                                  .toList()
                                ..sort();
                          if (!mounted) return;
                          final selected = await showSearch<String>(
                            context: context,
                            delegate: _StateSearchDelegate(
                              items,
                              title: 'Choose country',
                            ),
                          );
                          if (selected != null && selected.isNotEmpty) {
                            controllers['operatingCountry']!.text = selected;
                            controllers['operatingRegion']!.clear();
                          }
                        }
                      : field.key == 'operatingRegion'
                      ? () async {
                          final countries = await _readCountryStates();
                          final states =
                              countries[(RegExp(r'\(([A-Z]{2})\)$')
                                          .firstMatch(
                                            controllers['operatingCountry']!
                                                .text,
                                          )
                                          ?.group(1) ??
                                      controllers['operatingCountry']!.text)
                                  .toUpperCase()] ??
                              const <String>[];
                          if (states.isEmpty || !mounted) return;
                          final state = await showSearch<String>(
                            context: context,
                            delegate: _StateSearchDelegate(states),
                          );
                          if (state != null)
                            controllers['operatingRegion']!.text = state;
                        }
                      : null,
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? 'Required' : null,
                ),
              ),
            if (error != null) Text(error!),
            FilledButton(
              onPressed: saving ? null : _save,
              child: Text(saving ? 'Saving…' : widget.button),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StateSearchDelegate extends SearchDelegate<String> {
  _StateSearchDelegate(this.states, {this.title = 'Choose state or region'});
  final List<String> states;
  final String title;
  @override
  String get searchFieldLabel => title;
  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
  ];
  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, ''),
    icon: const Icon(Icons.arrow_back),
  );
  @override
  Widget buildResults(BuildContext context) => _results(context);
  @override
  Widget buildSuggestions(BuildContext context) => _results(context);
  Widget _results(BuildContext context) => ListView(
    children: [
      for (final state in states.where(
        (s) => s.toLowerCase().contains(query.toLowerCase()),
      ))
        ListTile(title: Text(state), onTap: () => close(context, state)),
    ],
  );
}
