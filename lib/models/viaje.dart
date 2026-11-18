class Viaje {
  final int idViaje;
  final DateTime fechaInicio;
  final DateTime? fechaFinal;
  final double lactitud;
  final double longitud;
  final String username;
  final int? idUser;
  final String idVehiculo;
  final String idRuta;
  final int? incidenciaId;

  // Relaciones anidadas (opcionales, vienen del endpoint Obtener-viaje-Id)
  final String? usuarioUsername;
  final String? vehiculoPlaca;
  final String? rutaNumero;
  final String? rutaNombre;

  Viaje({
    required this.idViaje,
    required this.fechaInicio,
    this.fechaFinal,
    required this.lactitud,
    required this.longitud,
    required this.username,
    this.idUser,
    required this.idVehiculo,
    required this.idRuta,
    this.incidenciaId,
    this.usuarioUsername,
    this.vehiculoPlaca,
    this.rutaNumero,
    this.rutaNombre,
  });

  /// Factory para parsear la lista de viajes en curso
  /// Response: { "id_viaje": 1, "fecha_inicio": "...", "fecha_final": "...", "lactitud": ..., "longitud": ... }
  factory Viaje.fromJson(Map<String, dynamic> json) {
    // Nested objects (present in Obtener-viaje-Id)
    String? usuarioUsername;
    int? parsedUserId;
    if (json['usuario'] != null && json['usuario'] is Map) {
      usuarioUsername = json['usuario']['username'] as String?;
      if (json['usuario']['user_id'] != null) {
        parsedUserId = int.tryParse(json['usuario']['user_id'].toString());
      }
    }

    if (parsedUserId == null && json['id_user'] != null) {
      parsedUserId = int.tryParse(json['id_user'].toString());
    }

    String? vehiculoPlaca;
    if (json['vehiculo'] != null && json['vehiculo'] is Map) {
      vehiculoPlaca = json['vehiculo']['placa'] as String?;
    }

    String? rutaNumero;
    String? rutaNombre;
    if (json['ruta'] != null && json['ruta'] is Map) {
      rutaNumero = json['ruta']['numero_ruta'] as String?;
      rutaNombre = json['ruta']['nombre'] as String?;
    }

    final parsedUsername = (json['username'] ??
            usuarioUsername ??
            (json['id_user'] != null ? json['id_user'].toString() : ''))
        as String;

    final double lat = ((json['lactitud'] ?? json['latitud'] ?? 0.0) as num).toDouble();
    final double lng = ((json['longitud'] ?? 0.0) as num).toDouble();

    final String vehiculoId = (json['id_vehiculo'] ??
            json['vehiculo_id'] ??
            json['vehiculo']?['placa'] ??
            '')
        .toString();

    final String rutaId = (json['id_ruta'] ??
            json['ruta_id'] ??
            json['ruta']?['numero_ruta'] ??
            '')
        .toString();

    return Viaje(
      idViaje: (json['id_viaje'] ?? 0) as int,
      fechaInicio: json['fecha_inicio'] != null
          ? DateTime.parse(json['fecha_inicio'] as String)
          : DateTime.now(),
      fechaFinal: json['fecha_final'] != null
          ? DateTime.parse(json['fecha_final'] as String)
          : null,
      lactitud: lat,
      longitud: lng,
      username: parsedUsername,
      idUser: parsedUserId,
      idVehiculo: vehiculoId,
      idRuta: rutaId,
      incidenciaId: json['incidencia_id'] as int?,
      usuarioUsername: usuarioUsername ?? (parsedUsername.isNotEmpty ? parsedUsername : null),
      vehiculoPlaca: vehiculoPlaca ?? (vehiculoId.isNotEmpty ? vehiculoId : null),
      rutaNumero: rutaNumero ?? (rutaId.isNotEmpty ? rutaId : null),
      rutaNombre: rutaNombre,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fecha_inicio': fechaInicio.toIso8601String(),
      'fecha_final': fechaFinal?.toIso8601String(),
      'lactitud': lactitud,
      'longitud': longitud,
      'username': username,
      if (idUser != null) 'id_user': idUser,
      'id_vehiculo': idVehiculo,
      'id_ruta': idRuta,
      'incidencia_id': incidenciaId,
    };
  }
}
