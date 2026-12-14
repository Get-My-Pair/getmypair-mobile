import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import 'secure_storage_service.dart';

/// Clears Keychain / encrypted storage after a fresh install.
///
/// SharedPreferences are wiped on uninstall, but iOS Keychain (and some
/// Android secure-storage paths) can retain tokens across reinstalls. A
/// missing [AppConstants.hasRunBeforeKey] flag means this is a new install.
Future<void> clearKeychainOnFreshInstall() async {
  final prefs = await SharedPreferences.getInstance();
  final hasRunBefore = prefs.getBool(AppConstants.hasRunBeforeKey) ?? false;
  if (hasRunBefore) return;

  await SecureStorageService().clearAll();
  await prefs.setBool(AppConstants.hasRunBeforeKey, true);
}
