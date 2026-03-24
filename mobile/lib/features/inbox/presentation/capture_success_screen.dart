import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';

/// Success screen shown after a capture is saved
class CaptureSuccessScreen extends ConsumerWidget {
  final String? captureId;

  const CaptureSuccessScreen({super.key, this.captureId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingXl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),

              // Success animation/icon
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 500),
                curve: Curves.elasticOut,
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: AppTheme.completedStatus.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_circle,
                        size: 60,
                        color: AppTheme.completedStatus,
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: AppTheme.spacingLg),

              // Title
              Text(
                'Captured!',
                style: theme.textTheme.headlineLarge,
              ),

              const SizedBox(height: AppTheme.spacingSm),

              // Subtitle
              Text(
                'Your capture has been saved and will be processed on your desktop.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: AppTheme.spacingXl),

              // Status info
              Container(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Column(
                  children: [
                    _StatusRow(
                      icon: Icons.cloud_upload_outlined,
                      label: 'Queued for sync',
                      status: 'Pending',
                      statusColor: AppTheme.pendingStatus,
                    ),
                    const Divider(height: AppTheme.spacingLg),
                    _StatusRow(
                      icon: Icons.desktop_mac_outlined,
                      label: 'Desktop processing',
                      status: 'Waiting',
                      statusColor: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => context.push(AppRoutes.compose),
                      child: const Text('Capture Another'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spacingMd),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => context.go(AppRoutes.inbox),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppTheme.spacingMd),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String status;
  final Color statusColor;

  const _StatusRow({
    required this.icon,
    required this.label,
    required this.status,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppTheme.spacingSm),
        Text(label, style: theme.textTheme.bodyMedium),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            status,
            style: theme.textTheme.labelSmall?.copyWith(color: statusColor),
          ),
        ),
      ],
    );
  }
}
