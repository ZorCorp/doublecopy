import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../shared/utils/url_detector.dart';
import 'captures_provider.dart';

/// Compose screen for creating new captures
class ComposeScreen extends ConsumerStatefulWidget {
  final String? initialContent;

  const ComposeScreen({super.key, this.initialContent});

  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  final _contentController = TextEditingController();
  final _titleController = TextEditingController();

  CaptureIntent _intent = CaptureIntent.capture;
  CaptureType _detectedType = CaptureType.idea;
  bool _isSubmitting = false;
  bool _showTitle = false;

  @override
  void initState() {
    super.initState();
    _contentController.addListener(_onContentChanged);

    // Set initial content if provided (e.g., from share intent)
    if (widget.initialContent != null && widget.initialContent!.isNotEmpty) {
      _contentController.text = widget.initialContent!;
      // Trigger type detection for initial content
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onContentChanged();
      });
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _onContentChanged() {
    final content = _contentController.text;
    final detectedType = UrlDetector.detectType(content);

    // Always call setState to update button enabled state
    setState(() {
      _detectedType = detectedType;
    });
  }

  Future<void> _submit() async {
    final content = _contentController.text.trim();
    if (content.isEmpty) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final capture = await ref.read(capturesNotifierProvider.notifier).createCapture(
            content: content,
            title: _titleController.text.trim().isEmpty ? null : _titleController.text.trim(),
            type: _detectedType,
            intent: _intent,
          );

      // Refresh inbox list immediately
      ref.invalidate(recentCapturesProvider);

      // Set the newly captured ID for highlighting in inbox
      ref.read(newlyCapturedIdProvider.notifier).state = capture.id;

      if (mounted) {
        // Go directly to inbox instead of success page
        context.go(AppRoutes.inbox);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Check if keyboard is visible
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
        title: const Text('New Capture'),
        actions: [
          // Auto-save indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingSm),
            child: Center(
              child: Text(
                'SAVED',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: GestureDetector(
        // Tap outside to dismiss keyboard
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            // Magic detect badge
            Container(
              margin: const EdgeInsets.all(AppTheme.spacingMd),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spacingSm,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Magic Detect Active',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),

            // Intent toggle
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
              child: _IntentToggle(
                value: _intent,
                onChanged: (intent) => setState(() => _intent = intent),
              ),
            ),

            const SizedBox(height: AppTheme.spacingMd),

            // Content input
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
                child: Column(
                  children: [
                    // Optional title field
                    if (_showTitle)
                      TextField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          hintText: 'Title (optional)',
                          border: InputBorder.none,
                        ),
                        style: theme.textTheme.titleLarge,
                      ),

                    // Main content field
                    Expanded(
                      child: TextField(
                        controller: _contentController,
                        decoration: InputDecoration(
                          hintText: _intent == CaptureIntent.capture
                              ? 'Paste a URL or type your idea...'
                              : 'Describe your plan in detail...',
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          border: InputBorder.none,
                        ),
                        style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontSize: 16,
                        ),
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Type chips and actions
            Container(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.surfaceVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Type chips - hide when keyboard is visible
                    if (!keyboardVisible) ...[
                      _TypeChips(
                        selectedType: _detectedType,
                        onTypeSelected: (type) => setState(() => _detectedType = type),
                      ),
                      const SizedBox(height: AppTheme.spacingMd),
                    ],

                    // Action buttons - always visible
                    Row(
                      children: [
                        // Add title button
                        IconButton(
                          icon: Icon(
                            _showTitle ? Icons.title : Icons.title_outlined,
                          ),
                          onPressed: () => setState(() => _showTitle = !_showTitle),
                          tooltip: 'Add title',
                        ),

                        const Spacer(),

                        // Capture button - wrapped to avoid infinite width issue
                        ElevatedButton.icon(
                          onPressed: _contentController.text.trim().isEmpty || _isSubmitting
                              ? null
                              : _submit,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(120, 48),
                          ),
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send),
                          label: Text(_isSubmitting ? 'Saving...' : 'Capture'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Intent toggle (Capture / Plan)
class _IntentToggle extends StatelessWidget {
  final CaptureIntent value;
  final ValueChanged<CaptureIntent> onChanged;

  const _IntentToggle({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _ToggleOption(
              label: 'Capture',
              icon: '⚡',
              isSelected: value == CaptureIntent.capture,
              onTap: () => onChanged(CaptureIntent.capture),
            ),
          ),
          Expanded(
            child: _ToggleOption(
              label: 'Plan',
              icon: '📋',
              isSelected: value == CaptureIntent.plan,
              onTap: () => onChanged(CaptureIntent.plan),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleOption extends StatelessWidget {
  final String label;
  final String icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ToggleOption({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingSm),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(icon),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: isSelected
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Type chips for content type selection
class _TypeChips extends StatelessWidget {
  final CaptureType selectedType;
  final ValueChanged<CaptureType> onTypeSelected;

  const _TypeChips({
    required this.selectedType,
    required this.onTypeSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Wrap(
      spacing: AppTheme.spacingSm,
      children: [
        // Active types
        ...CaptureType.values.map((type) {
          final isSelected = type == selectedType;
          return FilterChip(
            label: Text(type.displayName),
            selected: isSelected,
            onSelected: (_) => onTypeSelected(type),
          );
        }),

        // Coming soon types (disabled)
        _ComingSoonChip(label: 'Audio'),
        _ComingSoonChip(label: 'Image'),
        _ComingSoonChip(label: 'Video'),
      ],
    );
  }
}

/// Disabled "Coming Soon" chip for future features
class _ComingSoonChip extends StatelessWidget {
  final String label;

  const _ComingSoonChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Opacity(
      opacity: 0.5,
      child: Chip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'Soon',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 8,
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
