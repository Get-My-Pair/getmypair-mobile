import 'package:equatable/equatable.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

class AuthCheckStatus extends AuthEvent {
  const AuthCheckStatus();
}

class AuthSendOTP extends AuthEvent {
  final String mobile;
  /// Optional Android SMS Retriever app hash for silent autofill.
  final String? androidSmsHash;

  const AuthSendOTP(
    this.mobile, {
    this.androidSmsHash,
  });

  @override
  List<Object?> get props => [mobile, androidSmsHash];
}

class AuthVerifyOTP extends AuthEvent {
  final String mobile;
  final String otp;

  const AuthVerifyOTP({
    required this.mobile,
    required this.otp,
  });

  @override
  List<Object?> get props => [mobile, otp];
}

class AuthLoginWithEmail extends AuthEvent {
  final String email;
  final String password;

  const AuthLoginWithEmail({
    required this.email,
    required this.password,
  });

  @override
  List<Object?> get props => [email, password];
}

class AuthCompleteProfile extends AuthEvent {
  final String mobile;
  final String name;
  final DateTime dateOfBirth;
  final String gender;
  final String householdType;
  final Map<String, dynamic>? location;

  const AuthCompleteProfile({
    required this.mobile,
    required this.name,
    required this.dateOfBirth,
    required this.gender,
    required this.householdType,
    this.location,
  });

  @override
  List<Object?> get props => [mobile, name, dateOfBirth, gender, householdType, location];
}

class AuthLogout extends AuthEvent {
  const AuthLogout();
}

/// Permanently delete the signed-in account (primary profile).
class AuthDeleteAccount extends AuthEvent {
  const AuthDeleteAccount();
}

/// Refresh token rejected by the backend — clear session and show login.
class AuthSessionExpired extends AuthEvent {
  const AuthSessionExpired();
}

class AuthClearError extends AuthEvent {
  const AuthClearError();
}

