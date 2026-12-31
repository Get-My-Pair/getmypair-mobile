import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/user_facing_error.dart';
import '../../domain/entities/user.dart';
import '../../domain/usecases/check_auth_status.dart';
import '../../domain/usecases/clear_session_locally.dart';
import '../../domain/usecases/complete_profile.dart';
import '../../domain/usecases/delete_account.dart';
import '../../domain/usecases/get_current_user.dart';
import '../../domain/usecases/login_with_email.dart';
import '../../domain/usecases/logout.dart';
import '../../domain/usecases/send_otp.dart';
import '../../domain/usecases/verify_otp.dart';
import 'auth_event.dart';
import 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final SendOTP sendOTP;
  final VerifyOTP verifyOTP;
  final LoginWithEmail loginWithEmail;
  final CompleteProfile completeProfile;
  final GetCurrentUser getCurrentUser;
  final Logout logout;
  final DeleteAccount deleteAccount;
  final CheckAuthStatus checkAuthStatus;
  final ClearSessionLocally clearSessionLocally;

  AuthBloc({
    required this.sendOTP,
    required this.verifyOTP,
    required this.loginWithEmail,
    required this.completeProfile,
    required this.getCurrentUser,
    required this.logout,
    required this.deleteAccount,
    required this.checkAuthStatus,
    required this.clearSessionLocally,
  }) : super(const AuthInitial()) {
    on<AuthCheckStatus>(_onCheckStatus);
    on<AuthSendOTP>(_onSendOTP);
    on<AuthVerifyOTP>(_onVerifyOTP);
    on<AuthLoginWithEmail>(_onLoginWithEmail);
    on<AuthCompleteProfile>(_onCompleteProfile);
    on<AuthLogout>(_onLogout);
    on<AuthDeleteAccount>(_onDeleteAccount);
    on<AuthSessionExpired>(_onSessionExpired);
    on<AuthClearError>(_onClearError);
  }

  Future<void> _onCheckStatus(
    AuthCheckStatus event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    final result = await checkAuthStatus();
    final isAuthenticated = result.fold((_) => false, (value) => value);
    if (!isAuthenticated) {
      emit(const AuthUnauthenticated());
      return;
    }

    final userResult = await getCurrentUser();
    if (userResult.isLeft()) {
      final failure = userResult.fold((l) => l, (_) => null);
      // AuthenticationFailure is already cleared in the repository; ensure wipe.
      if (failure is AuthenticationFailure) {
        await clearSessionLocally();
      }
      emit(const AuthUnauthenticated());
      return;
    }
    userResult.fold(
      (_) {},
      (user) => emit(AuthAuthenticated(user)),
    );
  }

  Future<void> _onSendOTP(
    AuthSendOTP event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    // OTP is mandatory on every mobile login — never skip to home/session
    // via trusted-device (or any other) silent login from this path.
    final result = await sendOTP(
      event.mobile,
      androidSmsHash: event.androidSmsHash,
    );
    result.fold(
      (failure) => emit(AuthError(_mapFailureToMessage(failure))),
      (data) {
        // Datasource strips OTP in production release builds.
        final otpValue = data['otp'];
        String? otp;
        if (otpValue != null) {
          otp = otpValue is String ? otpValue : otpValue.toString();
          if (otp.trim().isEmpty) otp = null;
        }
        emit(AuthOTPSent(event.mobile, otp: otp));
      },
    );
  }

  Future<void> _onVerifyOTP(
    AuthVerifyOTP event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    final result = await verifyOTP(mobile: event.mobile, otp: event.otp);
    result.fold(
      (failure) => emit(AuthError(_mapFailureToMessage(failure))),
      (data) {
        final requiresProfileCompletion = data['requiresProfileCompletion'] as bool;
        final user = data['user'] as User?;

        if (requiresProfileCompletion) {
          emit(AuthOTPVerified(
            requiresProfileCompletion: true,
            mobile: event.mobile,
          ));
        } else {
          if (user != null) {
            emit(AuthOTPVerified(
              requiresProfileCompletion: false,
              mobile: event.mobile,
              user: user,
            ));
            emit(AuthAuthenticated(user));
          } else {
            emit(const AuthError('Failed to load user data'));
          }
        }
      },
    );
  }

  Future<void> _onLoginWithEmail(
    AuthLoginWithEmail event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    final result = await loginWithEmail(
      email: event.email,
      password: event.password,
    );
    result.fold(
      (failure) => emit(AuthError(_mapFailureToMessage(failure))),
      (data) {
        final user = data['user'] as User?;
        if (user != null) {
          emit(AuthAuthenticated(user));
        } else {
          emit(const AuthError('Failed to load user data'));
        }
      },
    );
  }

  Future<void> _onCompleteProfile(
    AuthCompleteProfile event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    final result = await completeProfile(
      mobile: event.mobile,
      name: event.name,
      dateOfBirth: event.dateOfBirth,
      gender: event.gender,
      householdType: event.householdType,
      location: event.location,
    );

    result.fold(
      (failure) => emit(AuthError(_mapFailureToMessage(failure))),
      (user) {
        emit(AuthProfileCompleted(user));
        emit(AuthAuthenticated(user));
      },
    );
  }

  Future<void> _onLogout(
    AuthLogout event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());

    final result = await logout();
    result.fold(
      (failure) => emit(AuthError(_mapFailureToMessage(failure))),
      (_) => emit(const AuthUnauthenticated()),
    );
  }

  Future<void> _onDeleteAccount(
    AuthDeleteAccount event,
    Emitter<AuthState> emit,
  ) async {
    final previous = state;
    emit(const AuthLoading());

    final result = await deleteAccount();
    if (result.isLeft()) {
      final failure = result.fold((l) => l, (_) => null)!;
      emit(AuthError(_mapFailureToMessage(failure)));
      // Keep the signed-in session so Profile can show the error and retry.
      if (previous is AuthAuthenticated) {
        emit(previous);
      }
      return;
    }
    emit(const AuthUnauthenticated());
  }

  Future<void> _onSessionExpired(
    AuthSessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    await clearSessionLocally();
    emit(const AuthUnauthenticated());
  }

  Future<void> _onClearError(
    AuthClearError event,
    Emitter<AuthState> emit,
  ) async {
    if (state is AuthError) {
      emit(const AuthUnauthenticated());
    }
  }

  String _mapFailureToMessage(Failure failure) {
    // Prefer typed network failures; otherwise classify from message text.
    if (failure is NetworkFailure) {
      return UserFacingError.networkMessage;
    }
    // UI never shows raw backend/API payloads.
    return UserFacingError.sanitize(failure.message);
  }
}

