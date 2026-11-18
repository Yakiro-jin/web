class RouteStop {
  final int? id;
  final String name;
  final double latitude;
  final double longitude;
  final String? description;
  final String? location;

  RouteStop({
    this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.description,
    this.location,
  });

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      if (description != null) 'description': description,
      if (location != null) 'location': location,
    };
  }

  factory RouteStop.fromJson(Map<String, dynamic> json) {
    int? parsedId;
    final rawId = json['id_control'] ?? json['id'] ?? json['control_id'];
    if (rawId != null) {
      parsedId = int.tryParse(rawId.toString());
    }

    double lat = 0.0;
    final rawLat = json['lactitud'] ?? json['latitud'] ?? json['latitude'];
    if (rawLat != null) {
      lat = double.tryParse(rawLat.toString()) ?? 0.0;
    }

    double lng = 0.0;
    final rawLng = json['longitud'] ?? json['longitude'];
    if (rawLng != null) {
      lng = double.tryParse(rawLng.toString()) ?? 0.0;
    }

    return RouteStop(
      id: parsedId,
      name: (json['nombre'] ?? json['name'] ?? '') as String,
      latitude: lat,
      longitude: lng,
      description: json['descripcion']?.toString(),
      location: json['ubicacion']?.toString(),
    );
  }
}

class TransportRoute {
  final String id; // maps to numero_ruta
  final String name; // maps to nombre
  final String description; // maps to descripcion
  final int fare; // maps to tarifa
  final String origin; // maps to origin / parada name
  final String destination; // maps to destination name
  final int? originId; // maps to origen_id (numero de paradas según especificación)
  final int? destinationId; // maps to destino_id (deprecado/opcional)
  final String cooperativeId; // maps to cooperativa_id
  final List<int> paradas; // IDs de las paradas [3, 4, 5]
  final List<RouteStop> stops;
  final DateTime createdAt;

  TransportRoute({
    required this.id,
    required this.name,
    required this.description,
    required this.fare,
    required this.origin,
    this.destination = '',
    this.originId,
    this.destinationId,
    required this.cooperativeId,
    this.paradas = const [],
    required this.stops,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'numero_ruta': id,
      'nombre': name,
      'descripcion': description,
      'tarifa': fare,
      'cooperativa_id': cooperativeId,
      'origen_id': paradas.isNotEmpty ? paradas.length : (originId ?? 0),
      'paradas': paradas,
      'stops': stops.map((s) => s.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory TransportRoute.fromJson(Map<String, dynamic> json) {
    // Determine cooperative ID
    String coopId = '';
    if (json['cooperativa'] != null && json['cooperativa'] is Map) {
      coopId = (json['cooperativa']['rif_cooperativa'] ?? json['cooperativa']['id'] ?? '') as String;
    } else {
      coopId = (json['cooperativa_id'] ?? json['cooperativeId'] ?? '') as String;
    }

    // Determine origin name and destination name
    String originName = 'Parada';
    if (json['origen'] != null && json['origen'] is Map) {
      originName = (json['origen']['nombre'] ?? json['origen']['name'] ?? 'Parada') as String;
    } else {
      originName = (json['origin'] ?? 'Parada') as String;
    }

    String destName = '';
    if (json['destino'] != null && json['destino'] is Map) {
      destName = (json['destino']['nombre'] ?? json['destino']['name'] ?? '') as String;
    } else {
      destName = (json['destination'] ?? '') as String;
    }

    // Parse paradas IDs
    final List<int> parsedParadaIds = [];
    final rawParadas = json['paradas'];
    if (rawParadas is List) {
      for (final p in rawParadas) {
        if (p is int) {
          parsedParadaIds.add(p);
        } else if (p is num) {
          parsedParadaIds.add(p.toInt());
        } else if (p is String) {
          final val = int.tryParse(p);
          if (val != null) parsedParadaIds.add(val);
        } else if (p is Map) {
          final idVal = p['id_control'] ?? p['id'];
          if (idVal != null) {
            final parsed = int.tryParse(idVal.toString());
            if (parsed != null) parsedParadaIds.add(parsed);
          }
        }
      }
    }

    // Parse stops objects
    List<RouteStop> parsedStops = [];
    if (json['stops'] is List) {
      parsedStops = (json['stops'] as List)
          .whereType<Map<String, dynamic>>()
          .map((s) => RouteStop.fromJson(s))
          .toList();
    } else if (rawParadas is List && rawParadas.isNotEmpty && rawParadas.first is Map) {
      parsedStops = rawParadas
          .map((s) => RouteStop.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList();
    }

    final int? rawOriginId = json['origen_id'] != null
        ? int.tryParse(json['origen_id'].toString())
        : null;

    return TransportRoute(
      id: (json['numero_ruta'] ?? json['id'] ?? '') as String,
      name: (json['nombre'] ?? json['name'] ?? '') as String,
      description: (json['descripcion'] ?? '') as String,
      fare: (json['tarifa'] != null ? int.tryParse(json['tarifa'].toString()) ?? 0 : (json['fare'] ?? 0)) as int,
      origin: originName,
      destination: destName,
      originId: rawOriginId,
      destinationId: json['destino_id'] as int?,
      cooperativeId: coopId,
      paradas: parsedParadaIds,
      stops: parsedStops,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  TransportRoute copyWith({
    String? id,
    String? name,
    String? description,
    int? fare,
    String? origin,
    String? destination,
    int? originId,
    int? destinationId,
    String? cooperativeId,
    List<int>? paradas,
    List<RouteStop>? stops,
    DateTime? createdAt,
  }) {
    return TransportRoute(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      fare: fare ?? this.fare,
      origin: origin ?? this.origin,
      destination: destination ?? this.destination,
      originId: originId ?? this.originId,
      destinationId: destinationId ?? this.destinationId,
      cooperativeId: cooperativeId ?? this.cooperativeId,
      paradas: paradas ?? this.paradas,
      stops: stops ?? this.stops,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
