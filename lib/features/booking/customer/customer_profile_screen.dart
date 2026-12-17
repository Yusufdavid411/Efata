import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/widgets/profile_photo.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/app_notification_banner_service.dart';
import '../../../shared/widgets/account_logout_card.dart';
import '../../settings/settings_screen.dart';
import 'passenger_account_guides.dart';
import 'passenger_support_chat.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({
    super.key,
    this.embedded = false,
    this.apiClient,
  });

  final bool embedded;
  final EfataApiClient? apiClient;

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  bool isUploading = false;

  EfataApiClient get _apiClient => widget.apiClient ?? EfataApiClient.instance;

  late Future<EfataAccount> _profile = _apiClient.getMe();

  void _reload() => setState(() {
    _profile = _apiClient.getMe();
  });

  Future<void> _save(Map<String, String> values) async {
    final updated = await _apiClient.updateProfile(values);
    if (mounted) {
      setState(() {
        _profile = Future.value(updated);
      });
    }
  }

  Future<void> uploadProfilePicture() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted || isUploading) return;
    setState(() => isUploading = true);

    try {
      final image = await ImagePicker().pickImage(source: source);
      if (image == null || !mounted) return;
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

  Future<void> showEditProfileForm(Map<String, dynamic> data) async {
    final nameController = TextEditingController(
      text: _customerNameFromData(data) ?? '',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Edit Profile",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Update your display name.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: EfataPalette.textSubtle,
                    height: 1.35,
                  ),
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),

                const SizedBox(height: 14),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () async {
                      final name = nameController.text.trim();

                      if (name.isEmpty) {
                        AppNotificationBannerService.error(
                          'Please enter your full name.',
                          title: 'Missing details',
                        );
                        return;
                      }

                      try {
                        await _save({'name': name});
                        if (!mounted) return;
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        AppNotificationBannerService.success(
                          'Profile updated successfully.',
                          title: 'Profile updated',
                        );
                      } catch (e) {
                        if (!mounted) return;
                        AppNotificationBannerService.error(
                          'Update failed: $e',
                          title: 'Update failed',
                        );
                      }
                    },
                    child: const Text("Save Changes"),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> showEditDetailSheet({
    required String field,
    required String title,
    required String currentValue,
    required TextInputType keyboardType,
    int maxLines = 1,
  }) async {
    final controller = TextEditingController(
      text: currentValue == 'Not added' ? '' : currentValue,
    );

    var submitting = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: EfataPalette.white,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit $title',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                keyboardType: keyboardType,
                maxLines: maxLines,
                decoration: InputDecoration(labelText: title),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (submitting) return;
                    final value = controller.text.trim();
                    if (value.isEmpty) {
                      AppNotificationBannerService.error(
                        '$title cannot be empty.',
                        title: 'Missing detail',
                      );
                      return;
                    }

                    submitting = true;
                    try {
                      if (field == 'email') {
                        final approved = await showDialog<bool>(
                          context: sheetContext,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Change your email?'),
                            content: Text(
                              'Send confirmation emails to $currentValue and '
                              '$value? Your current email stays in place until '
                              'you confirm from both inboxes.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Send confirmation emails'),
                              ),
                            ],
                          ),
                        );
                        if (approved != true || !sheetContext.mounted) return;
                        await _apiClient.requestEmailChange(value);
                      } else {
                        await _save({field: value});
                      }
                      if (!mounted) return;
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      AppNotificationBannerService.success(
                        field == 'email'
                            ? 'Check both your current and new inboxes for confirmation.'
                            : '$title updated successfully.',
                        title: field == 'email'
                            ? 'Confirm your email'
                            : 'Profile updated',
                      );
                    } catch (e) {
                      if (!mounted) return;
                      AppNotificationBannerService.error(
                        'Update failed: $e',
                        title: 'Update failed',
                      );
                    } finally {
                      submitting = false;
                    }
                  },
                  child: const Text('Save Changes'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget infoTile({
    required IconData icon,
    required String title,
    required String value,
    VoidCallback? onEdit,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(value),
      trailing: onEdit == null
          ? null
          : IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: onEdit,
              tooltip: 'Edit $title',
            ),
    );
  }

  String? _customerNameFromData(Map<String, dynamic> data) {
    final fullName = data['fullName']?.toString().trim();
    if (fullName != null && fullName.isNotEmpty) return fullName;

    final name = data['name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;

    return null;
  }

  Map<String, dynamic> _profileData(EfataAccount account) => {
    'name': account.displayName,
    'phone': account.phone,
    'address': account.customerProfile?['defaultPickupAddress'],
  };

  Widget _profileHeader(
    BuildContext context,
    EfataAccount user, {
    VoidCallback? onChangePhoto,
  }) {
    final fullName =
        _customerNameFromData(_profileData(user)) ?? 'Your profile';
    final theme = Theme.of(context);
    final photoUrl = user.photoUrl;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Stack(
            children: [
              ProfilePhoto(url: photoUrl),
              if (onChangePhoto != null)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: IconButton(
                      tooltip: 'Change profile photo',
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
                              Icons.add_a_photo_outlined,
                              color: EfataPalette.white,
                            ),
                      onPressed: isUploading ? null : onChangePhoto,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            fullName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
        ],
      ),
    );
  }

  void _openProfile() {
    _reload();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (pageContext, updatePage) {
            Future<void> edit(Future<void> Function() action) async {
              await action();
              if (pageContext.mounted) updatePage(() {});
            }

            return Scaffold(
              appBar: AppBar(
                title: const Text('Profile Info'),
                actions: [
                  IconButton(
                    tooltip: 'Refresh profile',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => updatePage(_reload),
                  ),
                ],
              ),
              body: FutureBuilder<EfataAccount>(
                future: _profile,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () => updatePage(_reload),
                        child: const Text('Retry profile'),
                      ),
                    );
                  }
                  final account = snapshot.data;
                  if (account == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final data = _profileData(account);

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _profileHeader(
                        pageContext,
                        account,
                        onChangePhoto: () => edit(uploadProfilePicture),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(20)),
                          side: BorderSide.none,
                        ),
                        child: Column(
                          children: [
                            infoTile(
                              icon: Icons.person_outline,
                              title: 'Name',
                              value: account.displayName,
                              onEdit: () =>
                                  edit(() => showEditProfileForm(data)),
                            ),
                            infoTile(
                              icon: Icons.phone_outlined,
                              title: 'Phone',
                              value: account.phone ?? 'Not added',
                              onEdit: () => edit(
                                () => showEditDetailSheet(
                                  field: 'phone',
                                  title: 'Phone',
                                  currentValue: account.phone ?? '',
                                  keyboardType: TextInputType.phone,
                                ),
                              ),
                            ),
                            infoTile(
                              icon: Icons.email_outlined,
                              title: 'Email',
                              value: account.email,
                              onEdit: () => edit(
                                () => showEditDetailSheet(
                                  field: 'email',
                                  title: 'Email',
                                  currentValue: account.email,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                              ),
                            ),
                            infoTile(
                              icon: Icons.location_on_outlined,
                              title: 'Address',
                              value: data['address']?.toString() ?? 'Not added',
                              onEdit: () => edit(
                                () => showEditDetailSheet(
                                  field: 'address',
                                  title: 'Address',
                                  currentValue:
                                      data['address']?.toString() ?? '',
                                  keyboardType: TextInputType.streetAddress,
                                  maxLines: 2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const SettingsScreen(isPassenger: true),
    ),
  );

  void _openSupportChat() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PassengerSupportChat(apiClient: _apiClient),
    ),
  );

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
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Chat with Efata Support',
                  icon: const Icon(Icons.support_agent_outlined),
                  onPressed: _openSupportChat,
                ),
                IconButton(
                  tooltip: 'Open settings',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: _openSettings,
                ),
              ],
            ),
            _profileHeader(context, user, onChangePhoto: uploadProfilePicture),
            const SizedBox(height: 12),
            _ProfileActionCard(
              children: [
                _ProfileActionTile(
                  icon: Icons.person_outline,
                  title: 'Profile Info',
                  subtitle: 'Manage your personal details',
                  onTap: _openProfile,
                ),
                _ProfileActionTile(
                  icon: Icons.settings_outlined,
                  title: 'Settings',
                  subtitle: 'Theme, notifications, and sign-in',
                  onTap: _openSettings,
                ),
                _ProfileActionTile(
                  icon: Icons.support_agent_outlined,
                  title: 'Help & Support',
                  subtitle: 'Get help with booking and tracking',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PassengerHelpScreen(apiClient: _apiClient),
                    ),
                  ),
                ),
                _ProfileActionTile(
                  icon: Icons.verified_user_outlined,
                  title: 'Trust & Safety',
                  subtitle: 'Account protection and delivery support',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PassengerSafetyScreen(
                        emailVerified: user.emailVerified,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const AccountLogoutCard(role: 'customer'),
            const SizedBox(height: 20),
          ],
        );
      },
    );

    if (widget.embedded) return content;

    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      bottomNavigationBar: const AppBottomNavigation(
        isDriver: false,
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
