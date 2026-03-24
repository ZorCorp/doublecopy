import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../core/logger.dart';
import '../../../shared/services/vault_detector.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../library/presentation/library_screen.dart';
import '../data/theme_provider.dart';
import '../data/vault_settings_provider.dart';

/// Debug mode provider
final debugModeProvider = StateProvider<bool>((ref) => false);

/// Settings screen
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _versionTapCount = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(currentUserProvider);
    final isDebugMode = ref.watch(debugModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        children: [
          // Account section
          _SectionHeader(title: 'Account'),
          if (user != null) _AccountCard(user: user),

          // Application section
          _SectionHeader(title: 'Application'),
          _SettingsTile(
            icon: Icons.sync,
            iconColor: AppTheme.completedStatus,
            title: 'GitHub Sync',
            subtitle: 'Connected',
            trailing: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.completedStatus,
              ),
            ),
          ),
          // Vault repository selection
          Consumer(
            builder: (context, ref, _) {
              final innerTheme = Theme.of(context);
              final effectiveVault = ref.watch(effectiveVaultProvider);
              final selectedVault = ref.watch(selectedVaultProvider);

              return _SettingsTile(
                icon: Icons.folder_special,
                title: 'Vault Repository',
                subtitle: effectiveVault.when(
                  data: (vault) => vault?.fullName ?? 'Not configured',
                  loading: () => 'Detecting...',
                  error: (e, __) => 'Error: $e',
                ),
                onTap: () => _showVaultPicker(context, ref),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selectedVault != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: innerTheme.colorScheme.primary.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Manual',
                            style: innerTheme.textTheme.labelSmall?.copyWith(
                              color: innerTheme.colorScheme.primary,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              );
            },
          ),
          // Preferences section
          _SectionHeader(title: 'Preferences'),
          Consumer(
            builder: (context, ref, _) {
              final themeMode = ref.watch(themeModeProvider);
              final isDark = themeMode == AppThemeMode.dark;

              return _SettingsTile(
                icon: isDark ? Icons.dark_mode : Icons.light_mode,
                title: 'Dark Mode',
                subtitle: themeMode.displayName,
                trailing: Switch(
                  value: isDark,
                  onChanged: (value) {
                    ref.read(themeModeProvider.notifier).setThemeMode(
                      value ? AppThemeMode.dark : AppThemeMode.light,
                    );
                  },
                ),
              );
            },
          ),
          _SettingsTile(
            icon: Icons.text_fields,
            title: 'Typography',
            subtitle: 'Medium',
            onTap: () {
              // TODO: Show typography options
            },
            trailing: const Icon(Icons.chevron_right),
          ),

          // Debug mode section (only visible when enabled)
          if (isDebugMode) ...[
            _SectionHeader(title: 'Debug Mode'),
            _SettingsTile(
              icon: Icons.bug_report,
              iconColor: Colors.orange,
              title: 'Debug Mode Active',
              subtitle: 'API responses logged',
              trailing: Switch(
                value: true,
                onChanged: (value) {
                  ref.read(debugModeProvider.notifier).state = value;
                  if (value) {
                    AppLogger.enableDebugMode();
                  } else {
                    AppLogger.disableDebugMode();
                  }
                },
              ),
            ),
            _SettingsTile(
              icon: Icons.download,
              title: 'Export Logs',
              onTap: () {
                final logs = AppLogger.exportLogs();
                // TODO: Share logs
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Logs: ${logs.length} chars')),
                );
              },
            ),
            _SettingsTile(
              icon: Icons.refresh,
              title: 'Force Sync',
              onTap: () {
                // TODO: Force sync
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Sync triggered')),
                );
              },
            ),
            _SettingsTile(
              icon: Icons.delete_sweep,
              title: 'Clear Cache',
              onTap: () {
                // TODO: Clear cache
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Cache cleared')),
                );
              },
            ),
          ],

          // Account actions section
          _SectionHeader(title: 'Account Actions'),
          _SettingsTile(
            icon: Icons.logout,
            iconColor: theme.colorScheme.error,
            title: 'Sign Out',
            titleColor: theme.colorScheme.error,
            onTap: () => _confirmSignOut(context),
          ),

          // Footer
          const SizedBox(height: AppTheme.spacingXl),
          Center(
            child: GestureDetector(
              onTap: () {
                _versionTapCount++;
                if (_versionTapCount >= 7) {
                  _versionTapCount = 0;
                  ref.read(debugModeProvider.notifier).state = !isDebugMode;
                  AppLogger.enableDebugMode();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isDebugMode ? 'Debug mode disabled' : 'Debug mode enabled',
                      ),
                    ),
                  );
                }
              },
              child: Text(
                'DoubleCopy v1.0.4',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingLg),
        ],
      ),
    );
  }

  void _showVaultPicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          return _VaultPickerSheet(scrollController: scrollController);
        },
      ),
    );
  }

  void _confirmSignOut(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out?'),
        content: const Text(
          'You will need to log in again to sync your captures.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(authStateProvider.notifier).logout();
              context.go(AppRoutes.login);
            },
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spacingMd,
        AppTheme.spacingLg,
        AppTheme.spacingMd,
        AppTheme.spacingSm,
      ),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final user;

  const _AccountCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundImage: NetworkImage(user.avatarUrl),
            ),
            const SizedBox(width: AppTheme.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.displayName,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    '@${user.login}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'Pro',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final Color? titleColor;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    this.iconColor,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListTile(
      leading: Icon(
        icon,
        color: iconColor ?? theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        title,
        style: titleColor != null ? TextStyle(color: titleColor) : null,
      ),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// Vault picker bottom sheet
class _VaultPickerSheet extends ConsumerWidget {
  final ScrollController scrollController;

  const _VaultPickerSheet({required this.scrollController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final detectedVaults = ref.watch(detectedVaultsProvider);
    final selectedVault = ref.watch(selectedVaultProvider);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Select Vault Repository',
                  style: theme.textTheme.titleLarge,
                ),
                if (selectedVault != null)
                  TextButton(
                    onPressed: () async {
                      await ref.read(selectedVaultProvider.notifier).clearSelection();
                      ref.invalidate(effectiveVaultProvider);
                      ref.invalidate(libraryNotesProvider);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Use Auto'),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
            child: Text(
              'Choose which GitHub repository contains your Obsidian vault',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(height: AppTheme.spacingMd),

          // Vault list
          Expanded(
            child: detectedVaults.when(
              data: (vaults) {
                if (vaults.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.folder_off,
                          size: 48,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: AppTheme.spacingMd),
                        Text(
                          'No Obsidian vaults found',
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: AppTheme.spacingSm),
                        Text(
                          'Make sure your vault is synced to GitHub\nwith the .obsidian folder',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  controller: scrollController,
                  itemCount: vaults.length,
                  itemBuilder: (context, index) {
                    final vault = vaults[index];
                    final isSelected = selectedVault?.fullName == vault.fullName;

                    return ListTile(
                      leading: Icon(
                        vault.isPrivate ? Icons.lock : Icons.public,
                        color: isSelected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        vault.repo,
                        style: TextStyle(
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? theme.colorScheme.primary : null,
                        ),
                      ),
                      subtitle: Text(vault.owner),
                      trailing: isSelected
                          ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                          : null,
                      onTap: () async {
                        await ref.read(selectedVaultProvider.notifier).selectVault(vault);
                        // Invalidate providers to reload with new vault
                        ref.invalidate(effectiveVaultProvider);
                        ref.invalidate(libraryNotesProvider);
                        if (context.mounted) Navigator.pop(context);
                      },
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: AppTheme.spacingMd),
                    Text('Error: $error'),
                    const SizedBox(height: AppTheme.spacingMd),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(detectedVaultsProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Refresh button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => ref.invalidate(detectedVaultsProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh Repositories'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
