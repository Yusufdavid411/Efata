import 'package:flutter/material.dart';
import '../../core/controllers/app_settings_controller.dart';
import '../../shared/widgets/account_logout_card.dart';
import '../../core/services/chat_notification_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.isPassenger = false});

  final bool isPassenger;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettingsController,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                "Appearance",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.map_outlined),
                  title: const Text('Map background'),
                  subtitle: Text(
                    appSettingsController.pendingSync
                        ? 'Saved on this device. Sync will retry at sign-in.'
                        : 'Show the map behind dashboard shortcuts.',
                  ),
                  value: appSettingsController.mapBackground,
                  onChanged: appSettingsController.updateMapBackground,
                ),
              ),
              if (!isPassenger) ...[
                const SizedBox(height: 20),
                const Text(
                  "Account",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const AccountLogoutCard(),
              ],
              const SizedBox(height: 20),
              const Text(
                "Preferences",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.notifications_outlined),
                      title: const Text("Order notifications"),
                      subtitle: const Text("Show delivery and payment updates"),
                      value: appSettingsController.orderNotificationsEnabled,
                      onChanged: (enabled) async {
                        if (enabled) {
                          await ChatNotificationService.instance
                              .requestPhonePermission();
                        }
                        await appSettingsController.updateOrderNotifications(
                          enabled,
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.mark_chat_unread_outlined),
                      title: const Text("Test chat notification"),
                      subtitle: const Text("Confirm alerts work on this phone"),
                      onTap: () async {
                        await ChatNotificationService.instance
                            .requestPhonePermission();
                        await ChatNotificationService.instance
                            .showTestNotification();
                      },
                    ),
                    const ListTile(
                      leading: Icon(Icons.language_outlined),
                      title: Text("Language"),
                      subtitle: Text("English"),
                    ),
                    if (!isPassenger)
                      const ListTile(
                        leading: Icon(Icons.help_outline),
                        title: Text("Help & Support"),
                        subtitle: Text("Contact admin from delivery chat"),
                      ),
                    const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text("App Version"),
                      subtitle: Text("1.0.0"),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
