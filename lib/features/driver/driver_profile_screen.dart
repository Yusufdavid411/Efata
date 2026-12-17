import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/widgets/profile_photo.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

import '../../core/services/app_notification_banner_service.dart';
import '../../core/services/auth_service.dart';
import '../../shared/widgets/app_bottom_navigation.dart';
import 'driver_onboarding_screen.dart';
import 'widgets/driver_earnings_summary.dart';

class DriverProfileScreen extends StatefulWidget {
  const DriverProfileScreen({
    super.key,
    this.embedded = false,
    this.onOpenJobs,
  });

  final bool embedded;
  final VoidCallback? onOpenJobs;

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  bool isUploading = false;

  late Future<EfataAccount> _profile = EfataApiClient.instance.getMe();
  Timer? _refreshTimer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refresh());
      }
    });
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = await EfataApiClient.instance.getMe();
      if (mounted)
        setState(() {
          _profile = Future.value(result);
        });
    } catch (_) {
      // Keep the last successful view during a temporary connection failure.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _reload() => setState(() {
    _profile = EfataApiClient.instance.getMe();
  });

  Future<void> _save(Map<String, String> values) async {
    final updated = await EfataApiClient.instance.updateProfile(values);
    if (mounted)
      setState(() {
        _profile = Future.value(updated);
      });
  }

  Future<void> uploadProfilePicture() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;

    setState(() => isUploading = true);

    try {
      final file = File(image.path);
      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/dk21bi5fg/image/upload',
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = 'profile_upload'
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final response = await request.send();
      final resBody = await response.stream.bytesToString();
      final data = jsonDecode(resBody);

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception(
          data['error']?['message'] ?? 'Cloudinary upload failed',
        );
      }

      final imageUrl = data['secure_url'];
      if (imageUrl == null) {
        throw Exception('No image URL returned from Cloudinary');
      }

      await _save({'photoUrl': imageUrl});

      if (!mounted) return;
      AppNotificationBannerService.success(
        'Profile picture updated.',
        title: 'Profile updated',
      );
    } catch (e) {
      if (!mounted) return;
      AppNotificationBannerService.error(
        'Upload failed: $e',
        title: 'Upload failed',
      );
    } finally {
      if (mounted) {
        setState(() => isUploading = false);
      }
    }
  }

  void _openSupport() => _openGuide('Driver Help', const [
    (
      'Delivery jobs',
      'Open Jobs to see your active delivery or completed jobs. Include the delivery reference when contacting Efata.',
    ),
    (
      'Driver verification',
      'Open Driver verification from your profile to check the status of your documents and read any review notes.',
    ),
    (
      'Earnings',
      'Open Earnings on your profile to review your delivery totals.',
    ),
  ]);

  void _openGuide(String title, List<(String, String)> topics) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final (heading, detail) in topics)
                Card(
                  child: ExpansionTile(
                    title: Text(heading),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(detail),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> confirmLogout() async {
    final shouldLogout = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: EfataPalette.white,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Log out of EFATA?',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'You will stop receiving delivery requests after logging out.',
              style: TextStyle(color: EfataPalette.textSubtle, height: 1.35),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: EfataPalette.error,
                foregroundColor: EfataPalette.white,
              ),
              onPressed: () => Navigator.pop(sheetContext, true),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Logout'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheetContext, false),
              child: const Text('Stay Logged In'),
            ),
          ],
        ),
      ),
    );

    if (shouldLogout != true) return;
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final content = FutureBuilder<EfataAccount>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _reload,
              child: const Text('Retry profile'),
            ),
          );
        }
        final user = snapshot.data;
        if (user == null)
          return const Center(child: CircularProgressIndicator());
        final data = <String, dynamic>{
          'name': user.displayName,
          'fullName': user.displayName,
          'phone': user.phone,
          'photoUrl': user.photoUrl,
          'profileCompleted': user.profileCompleted,
          ...?user.driverProfile,
          'address': user.customerProfile?['defaultPickupAddress'],
        };

        final name =
            data['fullName']?.toString() ??
            data['name']?.toString() ??
            'Driver profile not completed';
        final photoUrl = data['photoUrl']?.toString();
        final verificationStatus =
            data['verificationStatus']?.toString().toLowerCase() ??
            'incomplete';
        final profileCompleted = data['profileCompleted'] == true;
        final isVerified = verificationStatus == 'approved';
        final statusLabel = isVerified
            ? 'Verified Driver'
            : !profileCompleted
            ? 'Profile Incomplete'
            : verificationStatus == 'pending'
            ? 'Awaiting Review'
            : 'Not Verified';
        final statusColor = isVerified
            ? EfataPalette.success
            : verificationStatus == 'pending'
            ? EfataPalette.warning
            : EfataPalette.error;
        final statusIcon = isVerified
            ? Icons.verified_rounded
            : verificationStatus == 'pending'
            ? Icons.pending_actions_rounded
            : Icons.error_outline_rounded;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Help & Support',
                  onPressed: _openSupport,
                  icon: const Icon(Icons.support_agent_outlined),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => Navigator.pushNamed(context, '/settings'),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            Center(
              child: Column(
                children: [
                  Stack(
                    children: [
                      ProfilePhoto(url: photoUrl),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          child: IconButton(
                            icon: isUploading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: EfataPalette.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: EfataPalette.white,
                                  ),
                            onPressed: isUploading
                                ? null
                                : uploadProfilePicture,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            const DriverEarningsSummary(),
            const SizedBox(height: 16),

            _ProfileActionCard(
              children: [
                _ProfileActionTile(
                  icon: Icons.assignment_ind_outlined,
                  title: 'Driver verification',
                  subtitle:
                      'Driver details, contact checks and vehicle inspection',
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const DriverOnboardingScreen(returnToProfile: true),
                      ),
                    );
                    if (mounted) _reload();
                  },
                ),
                _ProfileActionTile(
                  icon: Icons.work_history_outlined,
                  title: 'Job History',
                  subtitle: 'Completed delivery records',
                  onTap:
                      widget.onOpenJobs ??
                      () => Navigator.pushNamed(context, '/driverJobs'),
                ),
                _ProfileActionTile(
                  icon: Icons.settings_outlined,
                  title: 'Settings',
                  subtitle: 'Theme, notifications, and sign-in',
                  onTap: () => Navigator.pushNamed(context, '/settings'),
                ),
                _ProfileActionTile(
                  icon: Icons.support_agent_outlined,
                  title: 'Help & Support',
                  subtitle: 'Get help with jobs, payouts, and verification',
                  onTap: _openSupport,
                ),
                _ProfileActionTile(
                  icon: Icons.verified_user_outlined,
                  title: 'Trust & Safety',
                  subtitle: 'Account protection and delivery support',
                  onTap: () => _openGuide('Trust & Safety', const [
                    (
                      'Protect your account',
                      'Keep your sign-in codes private and report unexpected changes to Efata.',
                    ),
                    (
                      'Report a safety issue',
                      'Get to a safe place first. If you need urgent help, contact local emergency services. Use Driver Help to report the incident to Efata.',
                    ),
                  ]),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _LogoutTile(onTap: confirmLogout),
            const SizedBox(height: 20),
          ],
        );
      },
    );

    if (widget.embedded) return content;

    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      bottomNavigationBar: const AppBottomNavigation(
        isDriver: true,
        currentIndex: 2,
      ),
      body: content,
    );
  }
}

class _ProfileActionCard extends StatelessWidget {
  const _ProfileActionCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide.none,
      ),
      child: Column(children: children),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  const _ProfileActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: EfataPalette.brandAccent),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _LogoutTile extends StatelessWidget {
  const _LogoutTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EfataPalette.roseErrorSurface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.logout_rounded, color: EfataPalette.error),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Logout',
                      style: TextStyle(
                        color: EfataPalette.errorStrong,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Stop receiving jobs on this device',
                      style: TextStyle(color: EfataPalette.textSubtle),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: EfataPalette.error),
            ],
          ),
        ),
      ),
    );
  }
}
