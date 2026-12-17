import 'package:flutter/material.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/efata_api_client.dart';
import '../theme/efata_palette.dart';

class AccountLogoutCard extends StatefulWidget {
  const AccountLogoutCard({super.key, this.role});

  final String? role;

  @override
  State<AccountLogoutCard> createState() => _AccountLogoutCardState();
}

class _AccountLogoutCardState extends State<AccountLogoutCard> {
  bool isLoggingOut = false;

  Future<void> confirmLogout() async {
    final role = widget.role ?? await _currentRole();
    if (!mounted) return;

    final body = role == 'driver'
        ? 'You will stop receiving delivery requests after logging out.'
        : 'You will need to sign in again before booking or tracking deliveries.';

    final shouldLogout = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: EfataPalette.white,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: EfataPalette.errorSurface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        color: EfataPalette.error,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Log out of EFATA?',
                            style: TextStyle(
                              color: EfataPalette.ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            body,
                            style: const TextStyle(
                              color: EfataPalette.textSubtle,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: EfataPalette.error,
                    foregroundColor: EfataPalette.white,
                  ),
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
      },
    );

    if (shouldLogout != true) return;

    setState(() => isLoggingOut = true);
    try {
      await AuthService().logout();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
    } finally {
      if (mounted) setState(() => isLoggingOut = false);
    }
  }

  Future<String> _currentRole() async {
    try {
      return (await EfataApiClient.instance.getMe()).role;
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide.none,
      ),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: EfataPalette.errorSurface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.logout_rounded, color: EfataPalette.error),
        ),
        title: const Text(
          'Logout',
          style: TextStyle(
            color: EfataPalette.error,
            fontWeight: FontWeight.w900,
          ),
        ),
        subtitle: const Text('Sign out on this device'),
        trailing: isLoggingOut
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.chevron_right_rounded),
        onTap: isLoggingOut ? null : confirmLogout,
      ),
    );
  }
}
