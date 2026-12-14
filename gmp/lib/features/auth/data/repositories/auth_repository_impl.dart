import 'package:dartz/dartz.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/network/network_info.dart';
import '../../../../core/utils/jwt_helper.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_local_datasource.dart';
import '../datasources/auth_remote_datasource.dart';
import '../models/login_response_model.dart';

/// Session: refresh when access expires; clear + force login when the backend
/// rejects the refresh token (401/403). Network/5xx never auto-logout.
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;
  final AuthLocalDataSource localDataSource;
  final NetworkInfo networkInfo;

  /// Serializes concurrent refresh calls so rotated refresh tokens are not raced.
  Future<Either<Failure, void>>? _refreshInFlight;

  AuthRepositoryImpl({
    required this.remoteDataSource,
    required this.localDataSource,
    required this.networkInfo,
  });

  Future<bool> _hasLocalSession() async {
    final refreshToken = await localDataSource.getRefreshToken();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      return true;
    }
    final accessToken = await localDataSource.getAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      return true;
    }
    final cachedUser = await localDataSource.getUser();
    return cachedUser != null;
  }

  Future<bool> _hasUsableRefreshToken() async {
    final refreshToken = await localDataSource.getRefreshToken();
    // Presence alone is enough — never treat JWT `exp` as auto-logout.
    return refreshToken != null && refreshToken.isNotEmpty;
  }

  /// Clears local session and notifies UI when the refresh token is rejected.
  Future<void> _forceSessionExpiry() async {
    try {
      await localDataSource.clearAll();
    } catch (_) {}
    SessionExpiryNotifier.notify();
  }

  bool _isAuthFailure(Failure failure) => failure is AuthenticationFailure;

  Future<void> _persistDeviceAuth(String mobile, LoginResponseModel response) async {
    final auth = response.data?.deviceAuth;
    if (auth == null ||
        auth.deviceId.isEmpty ||
        auth.deviceAuthToken.isEmpty) {
      return;
    }
    await localDataSource.saveDeviceAuth(
      mobile: mobile,
      deviceId: auth.deviceId,
      deviceAuthToken: auth.deviceAuthToken,
      expiresAt: auth.expiresAt,
    );
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> sendOTP(
    String mobile, {
    String? androidSmsHash,
  }) async {
    if (await networkInfo.isConnected) {
      try {
        final response = await remoteDataSource.sendOTP(
          mobile,
          androidSmsHash: androidSmsHash,
        );
        return Right(response);
      } on ServerException catch (e) {
        return Left(ServerFailure(e.message));
      } on NetworkException catch (e) {
        return Left(NetworkFailure(e.message));
      } catch (e) {
        return Left(ServerFailure('Unexpected error: ${e.toString()}'));
      }
    } else {
      return const Left(NetworkFailure(
        'No internet connection. Please check:\n'
        '1. Your device is connected to Wi-Fi or mobile data\n'
        '2. Backend server is accessible\n'
        '3. Firewall/VPN is not blocking connections'
      ));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> verifyOTP(String mobile, String otp) async {
    if (await networkInfo.isConnected) {
      try {
        final deviceId = await localDataSource.getOrCreateDeviceId();
        final response = await remoteDataSource.verifyOTP(
          mobile,
          otp,
          deviceId: deviceId,
        );
        
        // If existing user, save tokens and user data
        if (response.data?.tokens != null) {
          await localDataSource.saveTokens(response.data!.tokens!);
          if (response.data?.user != null) {
            await localDataSource.saveUser(response.data!.user!);
          }
          await _persistDeviceAuth(mobile, response);
        }

        return Right({
          'requiresProfileCompletion': response.data?.requiresProfileCompletion ?? false,
          'user': response.data?.user,
          'tokens': response.data?.tokens,
        });
      } on ServerException catch (e) {
        return Left(ServerFailure(e.message));
      } on NetworkException catch (e) {
        return Left(NetworkFailure(e.message));
      } catch (e) {
        return Left(ServerFailure('Unexpected error: ${e.toString()}'));
      }
    } else {
      return const Left(NetworkFailure(
        'No internet connection. Please check:\n'
        '1. Your device is connected to Wi-Fi or mobile data\n'
        '2. Backend server is accessible\n'
        '3. Firewall/VPN is not blocking connections'
      ));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> loginWithTrustedDevice(
    String mobile,
  ) async {
    try {
      final cred = await localDataSource.getDeviceAuthForMobile(mobile);
      if (cred == null) {
        return const Left(AuthenticationFailure('DEVICE_REAUTH_REQUIRED'));
      }

      if (!await networkInfo.isConnected) {
        return const Left(NetworkFailure(
          'No internet connection. Please check:\n'
          '1. Your device is connected to Wi-Fi or mobile data\n'
          '2. Backend server is accessible\n'
          '3. Firewall/VPN is not blocking connections',
        ));
      }

      try {
        final response = await remoteDataSource.loginWithTrustedDevice(
          mobile: mobile,
          deviceId: cred.deviceId,
          deviceAuthToken: cred.deviceAuthToken,
        );

        if (response.data?.tokens == null || response.data?.user == null) {
          await localDataSource.clearDeviceAuth();
          return const Left(AuthenticationFailure('DEVICE_REAUTH_REQUIRED'));
        }

        await localDataSource.saveTokens(response.data!.tokens!);
        await localDataSource.saveUser(response.data!.user!);
        await _persistDeviceAuth(mobile, response);

        return Right({
          'requiresProfileCompletion': false,
          'user': response.data!.user,
          'tokens': response.data!.tokens,
          'trustedLogin': true,
        });
      } on ServerException catch (e) {
        // Credential rejected — clear and fall back to OTP.
        await localDataSource.clearDeviceAuth();
        return Left(AuthenticationFailure(e.message));
      } on NetworkException catch (e) {
        return Left(NetworkFailure(e.message));
      } catch (e) {
        return Left(ServerFailure('Unexpected error: ${e.toString()}'));
      }
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> loginWithEmail({
    required String email,
    required String password,
  }) async {
    // Email login is not supported by the backend
    // Backend only supports mobile OTP authentication
    return const Left(ServerFailure('Email login is not supported. Please use mobile OTP authentication.'));
  }

  @override
  Future<Either<Failure, User>> completeProfile({
    required String mobile,
    required String name,
    required DateTime dateOfBirth,
    required String gender,
    required String householdType,
    Map<String, dynamic>? location,
  }) async {
    if (await networkInfo.isConnected) {
      try {
        final deviceId = await localDataSource.getOrCreateDeviceId();
        final response = await remoteDataSource.completeProfile(
          mobile: mobile,
          name: name,
          dateOfBirth: dateOfBirth,
          gender: gender,
          householdType: householdType,
          location: location,
          deviceId: deviceId,
        );

        // Save tokens if provided in response
        if (response.data?.tokens != null) {
          await localDataSource.saveTokens(response.data!.tokens!);
        }
        
        // Save user data
        if (response.data?.user != null) {
          await localDataSource.saveUser(response.data!.user!);
          await _persistDeviceAuth(mobile, response);
          return Right(response.data!.user!);
        } else {
          return const Left(ServerFailure('User data not found in response'));
        }
      } on ServerException catch (e) {
        return Left(ServerFailure(e.message));
      } on NetworkException catch (e) {
        return Left(NetworkFailure(e.message));
      } catch (e) {
        return Left(ServerFailure('Unexpected error: ${e.toString()}'));
      }
    } else {
      return const Left(NetworkFailure(
        'No internet connection. Please check:\n'
        '1. Your device is connected to Wi-Fi or mobile data\n'
        '2. Backend server is accessible\n'
        '3. Firewall/VPN is not blocking connections'
      ));
    }
  }

  @override
  Future<Either<Failure, User>> getCurrentUser() async {
    try {
      final cachedUser = await localDataSource.getUser();
      var accessToken = await localDataSource.getAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        final hasRefreshToken = await _hasUsableRefreshToken();
        if (!hasRefreshToken) {
          await _forceSessionExpiry();
          return const Left(
              AuthenticationFailure('No valid refresh token found'));
        }

        final refreshResult = await refreshToken();
        if (refreshResult.isLeft()) {
          // Auth rejected → already cleared in refreshToken().
          // Transient errors → keep cached profile when offline/unstable.
          final failure = refreshResult.fold(
            (l) => l,
            (_) => const AuthenticationFailure('Refresh failed'),
          );
          if (_isAuthFailure(failure)) return Left(failure);
          if (cachedUser != null) return Right(cachedUser);
          return Left(failure);
        }
        accessToken = await localDataSource.getAccessToken();
        if (accessToken == null || accessToken.isEmpty) {
          await _forceSessionExpiry();
          return const Left(
              AuthenticationFailure('No access token after refresh'));
        }
      }

      if (await networkInfo.isConnected) {
        try {
          var userModel = await remoteDataSource.getCurrentUser(accessToken);
          await localDataSource.saveUser(userModel);
          return Right(userModel);
        } on ServerException catch (e) {
          // Access token expired (401) – try refresh once and retry /me.
          if (e.statusCode == 401) {
            final refreshResult = await refreshToken();
            if (refreshResult.isRight()) {
              accessToken = await localDataSource.getAccessToken();
              if (accessToken != null) {
                try {
                  final userModel = await remoteDataSource.getCurrentUser(accessToken);
                  await localDataSource.saveUser(userModel);
                  return Right(userModel);
                } on ServerException catch (e2) {
                  // Backend temporarily failing after a successful refresh –
                  // keep the user logged in via cached profile.
                  if (cachedUser != null) {
                    return Right(cachedUser);
                  }
                  return Left(ServerFailure(e2.message));
                } on NetworkException catch (e2) {
                  if (cachedUser != null) {
                    return Right(cachedUser);
                  }
                  return Left(NetworkFailure(e2.message));
                }
              }
            }
            final failure = refreshResult.fold(
              (l) => l, (_) => ServerFailure(e.message));
            if (_isAuthFailure(failure)) return Left(failure);
            if (cachedUser != null) return Right(cachedUser);
            return Left(failure);
          }
          // Non-auth server errors should not force logout if we have cached user.
          if (cachedUser != null) {
            return Right(cachedUser);
          }
          return Left(ServerFailure(e.message));
        } on NetworkException catch (e) {
          if (cachedUser != null) {
            return Right(cachedUser);
          }
          return Left(NetworkFailure(e.message));
        }
      } else {
        // Try to get from cache
        final cachedUser = await localDataSource.getUser();
        if (cachedUser != null) {
          return Right(cachedUser);
        }
        return const Left(NetworkFailure('No internet connection and no cached user'));
      }
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, void>> logout() async {
    try {
      final refreshToken = await localDataSource.getRefreshToken();
      final accessToken = await localDataSource.getAccessToken();

      if (refreshToken != null && await networkInfo.isConnected) {
        try {
          await remoteDataSource.logout(refreshToken, accessToken);
        } catch (e) {
          // Continue to clear local storage even if API call fails
        }
      }

      await localDataSource.clearAll();
      return const Right(null);
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, void>> deleteAccount() async {
    try {
      final accessToken = await localDataSource.getAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        return const Left(AuthenticationFailure('Not signed in'));
      }
      if (!await networkInfo.isConnected) {
        return const Left(NetworkFailure('No internet connection'));
      }

      try {
        await remoteDataSource.deleteAccount(accessToken);
      } on ServerException catch (e) {
        // If token expired, try one refresh then delete again.
        if (e.statusCode == 401) {
          final refreshResult = await refreshToken();
          if (refreshResult.isLeft()) {
            return Left(AuthenticationFailure(e.message));
          }
          final retryToken = await localDataSource.getAccessToken();
          if (retryToken == null || retryToken.isEmpty) {
            return Left(AuthenticationFailure(e.message));
          }
          await remoteDataSource.deleteAccount(retryToken);
        } else {
          return Left(ServerFailure(e.message));
        }
      }

      // Account is gone — wipe session + trusted-device credentials.
      try {
        await localDataSource.clearDeviceAuth();
      } catch (_) {}
      await localDataSource.clearAll();
      return const Right(null);
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, bool>> isAuthenticated() async {
    try {
      // Logged in = local session present (cleared on logout / rejected refresh).
      return Right(await _hasLocalSession());
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, void>> refreshToken() async {
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;

    final future = _refreshTokenUnlocked();
    _refreshInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    }
  }

  Future<Either<Failure, void>> _refreshTokenUnlocked() async {
    try {
      final refreshToken = await localDataSource.getRefreshToken();
      if (refreshToken == null) {
        await _forceSessionExpiry();
        return const Left(AuthenticationFailure('No refresh token found'));
      }

      if (await networkInfo.isConnected) {
        try {
          // Get new access token from backend
          final newAccessToken =
              await remoteDataSource.refreshToken(refreshToken);

          // Save the new access token
          await localDataSource.saveAccessToken(newAccessToken);

          return const Right(null);
        } on ServerException catch (e) {
          final message = e.message.toLowerCase();
          final isRefreshAuthFailure = e.statusCode == 401 ||
              e.statusCode == 403 ||
              message.contains('refresh token') ||
              message.contains('invalid token') ||
              message.contains('token expired') ||
              message.contains('jwt expired') ||
              message.contains('unauthorized');
          if (isRefreshAuthFailure) {
            await _forceSessionExpiry();
            return Left(AuthenticationFailure(e.message));
          }
          return Left(ServerFailure(e.message));
        } on NetworkException catch (e) {
          return Left(NetworkFailure(e.message));
        }
      } else {
        return const Left(NetworkFailure('No internet connection'));
      }
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, String>> getValidAccessToken() async {
    try {
      var accessToken = await localDataSource.getAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        // Missing access token → refresh; auth rejection clears session.
        final refreshResult = await refreshToken();
        if (refreshResult.isLeft()) {
          final failure = refreshResult.fold(
            (l) => l,
            (_) => const AuthenticationFailure('Refresh failed'),
          );
          return Left(failure);
        }
        accessToken = await localDataSource.getAccessToken();
        if (accessToken == null || accessToken.isEmpty) {
          await _forceSessionExpiry();
          return const Left(
              AuthenticationFailure('No access token after refresh'));
        }
      }
      // Refresh proactively only when token has a parsable `exp` claim.
      // If token format is opaque/non-JWT, defer to backend 401 handling instead
      // of forcing refresh locally and risking premature session expiry.
      final exp = JwtHelper.getTokenExpiration(accessToken);
      final shouldRefresh = exp != null &&
          (DateTime.now().isAfter(exp) ||
              exp.difference(DateTime.now()).inSeconds < 60);
      if (shouldRefresh) {
        final refreshResult = await refreshToken();
        if (refreshResult.isLeft()) {
          final failure = refreshResult.fold(
            (l) => l,
            (_) => const AuthenticationFailure('Refresh failed'),
          );
          return Left(failure);
        }
        accessToken = await localDataSource.getAccessToken();
        if (accessToken == null) {
          await _forceSessionExpiry();
          return const Left(
              AuthenticationFailure('No access token after refresh'));
        }
      }
      return Right(accessToken);
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }

  @override
  Future<Either<Failure, void>> clearSessionLocally() async {
    try {
      await localDataSource.clearAll();
      return const Right(null);
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(CacheFailure('Unexpected error: ${e.toString()}'));
    }
  }
}

