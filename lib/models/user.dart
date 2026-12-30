class User {
  final String username;
  final String token;
  final String rol;
  final String cooperativaId;

  User({
    required this.username,
    required this.token,
    this.rol = '',
    this.cooperativaId = '',
  });

  String get normalizedRol => rol.trim().toLowerCase();
  bool get isSuperadmin => normalizedRol == 'superadmin';
  bool get isAdmin => normalizedRol == 'admin';

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'token': token,
      'rol': rol,
      'cooperativaId': cooperativaId,
    };
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      username: json['username'] as String? ?? '',
      token: json['token'] as String? ?? '',
      rol: json['rol'] as String? ?? '',
      cooperativaId: json['cooperativaId'] as String? ?? '',
    );
  }
}
