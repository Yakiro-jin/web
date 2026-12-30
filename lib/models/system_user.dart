class SystemUser {
  final String id;
  final String username;
  final String nombre;
  final String apellido;
  final String cedula;
  final String rol;
  final String correo;
  final String password;
  final String cooperativaId;
  final bool status;

  SystemUser({
    required this.id,
    required this.username,
    required this.nombre,
    required this.apellido,
    required this.cedula,
    required this.rol,
    required this.correo,
    required this.password,
    required this.cooperativaId,
    required this.status,
  });

  /// Nombre completo de la persona asociada (o vacío si no hay datos).
  String get fullName =>
      [nombre.trim(), apellido.trim()].where((p) => p.isNotEmpty).join(' ');

  /// Nombre para mostrar en la interfaz.
  String get displayName => fullName.isNotEmpty ? fullName : username;

  /// Iniciales para avatares.
  String get initials {
    final source = displayName.trim();
    if (source.isEmpty) return '?';
    final parts =
        source.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return source
        .substring(0, source.length >= 2 ? 2 : 1)
        .toUpperCase();
  }

  SystemUser copyWith({
    String? id,
    String? username,
    String? nombre,
    String? apellido,
    String? cedula,
    String? rol,
    String? correo,
    String? password,
    String? cooperativaId,
    bool? status,
  }) {
    return SystemUser(
      id: id ?? this.id,
      username: username ?? this.username,
      nombre: nombre ?? this.nombre,
      apellido: apellido ?? this.apellido,
      cedula: cedula ?? this.cedula,
      rol: rol ?? this.rol,
      correo: correo ?? this.correo,
      password: password ?? this.password,
      cooperativaId: cooperativaId ?? this.cooperativaId,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'nombre': nombre,
      'apellido': apellido,
      'cedula': cedula,
      'rol': rol,
      'correo': correo,
      'password': password,
      'cooperativaId': cooperativaId,
      'status': status,
    };
  }

  factory SystemUser.fromJson(Map<String, dynamic> json) {
    // Extract nested relation objects if present
    String extractedCedula = '';
    String extractedNombre = '';
    String extractedApellido = '';
    String extractedCorreo = '';
    if (json['persona'] is Map) {
      final persona = json['persona'] as Map;
      extractedCedula = (persona['cedula'] ?? '').toString();
      extractedNombre = (persona['nombre'] ?? '').toString();
      extractedApellido = (persona['apellido'] ?? '').toString();
      extractedCorreo = (persona['email'] ?? '').toString();
    }
    if (json['cedula_id'] != null) {
      if (json['cedula_id'] is Map) {
        extractedCedula = (json['cedula_id']['cedula'] ?? '').toString();
        extractedNombre = (json['cedula_id']['nombre'] ?? '').toString();
        extractedApellido = (json['cedula_id']['apellido'] ?? '').toString();
        extractedCorreo = (json['cedula_id']['email'] ?? '').toString();
      } else {
        extractedCedula = json['cedula_id'].toString();
      }
    }

    String extractedCoop = '';
    if (json['cooperativa_id'] != null) {
      if (json['cooperativa_id'] is Map) {
        extractedCoop = (json['cooperativa_id']['rif_cooperativa'] ??
                json['cooperativa_id']['id'] ??
                json['cooperativa_id']['nombre'] ??
                '')
            .toString();
      } else {
        extractedCoop = json['cooperativa_id'].toString();
      }
    } else if (json['cooperativa'] is Map) {
      final coop = json['cooperativa'] as Map;
      extractedCoop = (coop['rif_cooperativa'] ?? coop['id'] ?? coop['nombre'] ?? '')
          .toString();
    } else if (json['cooperativa_rif'] != null) {
      extractedCoop = json['cooperativa_rif'].toString();
    } else if (json['cooperativa_nombre'] != null) {
      extractedCoop = json['cooperativa_nombre'].toString();
    }

    final nombreVal = extractedNombre.isNotEmpty 
        ? extractedNombre 
        : (json['persona_nombre'] ?? json['nombre'] ?? '').toString();
    final apellidoVal = extractedApellido.isNotEmpty 
        ? extractedApellido 
        : (json['persona_apellido'] ?? json['apellido'] ?? '').toString();

    return SystemUser(
      id: (json['user_id'] ?? json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      nombre: nombreVal,
      apellido: apellidoVal,
      cedula: extractedCedula.isNotEmpty ? extractedCedula : (json['persona_cedula'] ?? json['cedula'] ?? '').toString(),
      rol: (json['rol'] ?? '').toString(),
      correo: extractedCorreo.isNotEmpty ? extractedCorreo : (json['correo'] ?? '').toString(),
      password: (json['password'] ?? json['contrasena'] ?? '').toString(),
      cooperativaId: extractedCoop.isNotEmpty ? extractedCoop : (json['cooperativaId'] ?? '').toString(),
      status: json['status'] is bool ? json['status'] as bool : true,
    );
  }
}
