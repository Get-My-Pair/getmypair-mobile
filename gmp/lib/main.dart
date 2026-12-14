import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'core/navigation/app_navigator.dart';
import 'core/storage/fresh_install_guard.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/bloc/auth_event.dart';
import 'features/auth/presentation/bloc/auth_state.dart';
import 'features/auth/presentation/pages/app_splash_screen.dart';
import 'injection_container.dart' as di;
import 'routes.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    _configureAndroidPhotoPicker();
  }
  // SharedPreferences wipe on uninstall; Keychain often does not — clear once.
  await clearKeychainOnFreshInstall();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await di.init();
  runApp(const MyApp());
}

/// Use the system photo picker on Android (no READ_MEDIA_* permissions).
void _configureAndroidPhotoPicker() {
  if (!Platform.isAndroid) return;
  final platform = ImagePickerPlatform.instance;
  if (platform is ImagePickerAndroid) {
    platform.useAndroidPhotoPicker = true;
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        final bloc = di.sl<AuthBloc>();
        SessionExpiryNotifier.onSessionExpired = () {
          bloc.add(const AuthSessionExpired());
        };
        return bloc..add(const AuthCheckStatus());
      },
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (prev, curr) =>
            curr is AuthUnauthenticated && prev is AuthAuthenticated,
        listener: (context, state) {
          navigateToLoginAfterSessionExpiry();
        },
        child: MaterialApp(
          title: 'GetMyPair',
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            // Clamp accessibility text scaling to a safe responsive range
            // to avoid layout overflows on compact devices.
            final scaledMediaQuery = mediaQuery.copyWith(
              textScaler: mediaQuery.textScaler.clamp(
                minScaleFactor: 0.9,
                maxScaleFactor: 1.15,
              ),
            );
            return MediaQuery(
              data: scaledMediaQuery,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const SplashScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      ),
    );
  }
}
