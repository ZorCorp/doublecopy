import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/logger.dart';
import '../../../shared/services/vault_detector.dart';
import '../../auth/presentation/auth_provider.dart';

/// Keys for vault settings storage
const String _selectedVaultOwnerKey = 'selected_vault_owner';
const String _selectedVaultRepoKey = 'selected_vault_repo';

/// Eager vault detection - triggers immediately when user logs in
/// Watch this provider early in the app to start detection ASAP
final eagerVaultDetectionProvider = FutureProvider<VaultConfig?>((ref) async {
  final authAsync = ref.watch(authStateProvider);
  final authState = authAsync.valueOrNull;

  if (authState == null || !authState.isAuthenticated || authState.accessToken == null) {
    return null;
  }

  if (authState.accessToken == 'debug-token-for-testing') {
    return VaultConfig(owner: 'debug', repo: 'test-vault');
  }

  AppLogger.i('Starting eager vault detection...');
  final detector = ref.read(vaultDetectorProvider(authState.accessToken!));
  final config = await detector.getVaultConfig();
  AppLogger.i('Eager vault detection complete: ${config?.fullName ?? 'none found'}');
  return config;
});

/// Provider for loading all detected vault repositories
final detectedVaultsProvider = FutureProvider<List<VaultConfig>>((ref) async {
  final authAsync = ref.watch(authStateProvider);
  final authState = authAsync.valueOrNull;

  if (authState == null || !authState.isAuthenticated || authState.accessToken == null) {
    return [];
  }

  // Skip for debug token
  if (authState.accessToken == 'debug-token-for-testing') {
    return [
      VaultConfig(owner: 'debug', repo: 'test-vault'),
      VaultConfig(owner: 'debug', repo: 'another-vault'),
    ];
  }

  final detector = ref.read(vaultDetectorProvider(authState.accessToken!));
  return detector.detectVaultRepos();
});

/// Notifier for managing selected vault
class SelectedVaultNotifier extends StateNotifier<VaultConfig?> {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  SelectedVaultNotifier() : super(null) {
    _loadSavedVault();
  }

  Future<void> _loadSavedVault() async {
    final owner = await _storage.read(key: _selectedVaultOwnerKey);
    final repo = await _storage.read(key: _selectedVaultRepoKey);

    if (owner != null && repo != null) {
      state = VaultConfig(owner: owner, repo: repo);
    }
  }

  Future<void> selectVault(VaultConfig vault) async {
    await _storage.write(key: _selectedVaultOwnerKey, value: vault.owner);
    await _storage.write(key: _selectedVaultRepoKey, value: vault.repo);

    // Also update the vault detector's cache
    await _storage.write(key: 'detected_vault_owner', value: vault.owner);
    await _storage.write(key: 'detected_vault_repo', value: vault.repo);

    state = vault;
  }

  Future<void> clearSelection() async {
    await _storage.delete(key: _selectedVaultOwnerKey);
    await _storage.delete(key: _selectedVaultRepoKey);
    await _storage.delete(key: 'detected_vault_owner');
    await _storage.delete(key: 'detected_vault_repo');
    state = null;
  }
}

/// Provider for selected vault
final selectedVaultProvider = StateNotifierProvider<SelectedVaultNotifier, VaultConfig?>((ref) {
  return SelectedVaultNotifier();
});

/// Provider that returns the effective vault to use (selected or auto-detected)
final effectiveVaultProvider = FutureProvider<VaultConfig?>((ref) async {
  // First check if user has manually selected a vault
  final selectedVault = ref.watch(selectedVaultProvider);
  if (selectedVault != null) {
    return selectedVault;
  }

  // Fall back to auto-detection
  final authAsync = ref.watch(authStateProvider);
  final authState = authAsync.valueOrNull;

  if (authState == null || !authState.isAuthenticated || authState.accessToken == null) {
    return null;
  }

  if (authState.accessToken == 'debug-token-for-testing') {
    return VaultConfig(owner: 'debug', repo: 'test-vault');
  }

  final detector = ref.read(vaultDetectorProvider(authState.accessToken!));
  return detector.getVaultConfig();
});
