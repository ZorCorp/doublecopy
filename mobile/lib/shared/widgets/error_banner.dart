import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Dismissible error banner for contextual errors
class ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onDismiss;
  final VoidCallback? onRetry;
  final ErrorBannerType type;

  const ErrorBanner({
    super.key,
    required this.message,
    this.onDismiss,
    this.onRetry,
    this.type = ErrorBannerType.error,
  });

  factory ErrorBanner.error({
    required String message,
    VoidCallback? onDismiss,
    VoidCallback? onRetry,
  }) {
    return ErrorBanner(
      message: message,
      onDismiss: onDismiss,
      onRetry: onRetry,
      type: ErrorBannerType.error,
    );
  }

  factory ErrorBanner.warning({
    required String message,
    VoidCallback? onDismiss,
  }) {
    return ErrorBanner(
      message: message,
      onDismiss: onDismiss,
      type: ErrorBannerType.warning,
    );
  }

  factory ErrorBanner.info({
    required String message,
    VoidCallback? onDismiss,
  }) {
    return ErrorBanner(
      message: message,
      onDismiss: onDismiss,
      type: ErrorBannerType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacingMd,
        vertical: AppTheme.spacingSm,
      ),
      color: _getBackgroundColor(),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Icon(
              _getIcon(),
              size: 20,
              color: _getTextColor(),
            ),
            const SizedBox(width: AppTheme.spacingSm),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _getTextColor(),
                ),
              ),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: _getTextColor(),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Retry'),
              ),
            if (onDismiss != null)
              IconButton(
                icon: Icon(Icons.close, size: 18, color: _getTextColor()),
                onPressed: onDismiss,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ),
    );
  }

  Color _getBackgroundColor() {
    switch (type) {
      case ErrorBannerType.error:
        return AppTheme.failedStatus.withOpacity(0.15);
      case ErrorBannerType.warning:
        return AppTheme.processingStatus.withOpacity(0.15);
      case ErrorBannerType.info:
        return AppTheme.pendingStatus.withOpacity(0.15);
    }
  }

  Color _getTextColor() {
    switch (type) {
      case ErrorBannerType.error:
        return AppTheme.failedStatus;
      case ErrorBannerType.warning:
        return AppTheme.processingStatus;
      case ErrorBannerType.info:
        return AppTheme.pendingStatus;
    }
  }

  IconData _getIcon() {
    switch (type) {
      case ErrorBannerType.error:
        return Icons.error_outline;
      case ErrorBannerType.warning:
        return Icons.warning_amber_outlined;
      case ErrorBannerType.info:
        return Icons.info_outline;
    }
  }
}

enum ErrorBannerType {
  error,
  warning,
  info,
}

/// Auth expired modal dialog
class AuthExpiredDialog extends StatelessWidget {
  final VoidCallback onRelogin;

  const AuthExpiredDialog({
    super.key,
    required this.onRelogin,
  });

  static Future<void> show(BuildContext context, {required VoidCallback onRelogin}) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AuthExpiredDialog(onRelogin: onRelogin),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.lock_outline, color: theme.colorScheme.error),
          const SizedBox(width: AppTheme.spacingSm),
          const Text('Session Expired'),
        ],
      ),
      content: const Text(
        'Your GitHub session has expired. Please log in again to continue syncing.',
      ),
      actions: [
        ElevatedButton(
          onPressed: onRelogin,
          child: const Text('Log In Again'),
        ),
      ],
    );
  }
}
