import '../../core/config/brand_terms.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_corners.dart';

import 'auth_heading.dart';
import 'customer_register_screen.dart';
import 'driver_register_screen.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 484),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 36, 22, 24),
              children: [
                const AuthHeading(
                  title: 'Create an account',
                  subtitle: 'Choose how you’ll use Efata.',
                  centered: true,
                ),
                const SizedBox(height: 32),
                _RoleCard(
                  icon: Icons.inventory_2_outlined,
                  title: BrandTerms.passenger,
                  subtitle: 'Book transport and track your deliveries.',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CustomerRegisterScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _RoleCard(
                  icon: Icons.local_shipping_outlined,
                  title: 'Driver',
                  subtitle:
                      'Accept delivery jobs and manage your availability.',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DriverRegisterScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        onTap: onTap,
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: EfataCorners.control,
          ),
          child: Icon(icon, color: colors.onPrimaryContainer, size: 24),
        ),
        title: Text(title, style: theme.textTheme.titleMedium),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
