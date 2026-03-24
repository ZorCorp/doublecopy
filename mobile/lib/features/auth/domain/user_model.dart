import 'package:equatable/equatable.dart';

/// GitHub user model
class UserModel extends Equatable {
  final String id;
  final String login;
  final String? name;
  final String? email;
  final String avatarUrl;
  final String? bio;

  const UserModel({
    required this.id,
    required this.login,
    this.name,
    this.email,
    required this.avatarUrl,
    this.bio,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'].toString(),
      login: json['login'] as String,
      name: json['name'] as String?,
      email: json['email'] as String?,
      avatarUrl: json['avatar_url'] as String,
      bio: json['bio'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'login': login,
      'name': name,
      'email': email,
      'avatar_url': avatarUrl,
      'bio': bio,
    };
  }

  String get displayName => name ?? login;

  @override
  List<Object?> get props => [id, login, name, email, avatarUrl, bio];
}

/// Authentication state
class AuthState extends Equatable {
  final UserModel? user;
  final String? accessToken;
  final bool hasCompletedOnboarding;
  final DateTime? tokenExpiresAt;

  const AuthState({
    this.user,
    this.accessToken,
    this.hasCompletedOnboarding = false,
    this.tokenExpiresAt,
  });

  bool get isAuthenticated => user != null && accessToken != null;

  AuthState copyWith({
    UserModel? user,
    String? accessToken,
    bool? hasCompletedOnboarding,
    DateTime? tokenExpiresAt,
  }) {
    return AuthState(
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      hasCompletedOnboarding: hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      tokenExpiresAt: tokenExpiresAt ?? this.tokenExpiresAt,
    );
  }

  factory AuthState.initial() => const AuthState();

  factory AuthState.fromJson(Map<String, dynamic> json) {
    return AuthState(
      user: json['user'] != null
          ? UserModel.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      accessToken: json['access_token'] as String?,
      hasCompletedOnboarding: json['has_completed_onboarding'] as bool? ?? false,
      tokenExpiresAt: json['token_expires_at'] != null
          ? DateTime.parse(json['token_expires_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user': user?.toJson(),
      'access_token': accessToken,
      'has_completed_onboarding': hasCompletedOnboarding,
      'token_expires_at': tokenExpiresAt?.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [user, accessToken, hasCompletedOnboarding, tokenExpiresAt];
}
