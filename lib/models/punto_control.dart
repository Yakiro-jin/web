class PuntoControl {
  final int id;
  final String nombre;
  final String descripcion;
  final String ubicacion;
  final double lactitud;
  final double longitud;

  PuntoControl({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.ubicacion,
    required this.lactitud,
    required this.longitud,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'ubicacion': ubicacion,
      'lactitud': lactitud,
      'longitud': longitud,
    };
  }

  factory PuntoControl.fromJson(Map<String, dynamic> json) {
    double parseDouble(dynamic val) {
      if (val == null) return 0.0;
      if (val is num) return val.toDouble();
      if (val is String) {
        return double.tryParse(val.replaceAll(',', '.').trim()) ?? 0.0;
      }
      return 0.0;
    }

    int parseInt(dynamic val) {
      if (val == null) return 0;
      if (val is num) return val.toInt();
      if (val is String) {
        return int.tryParse(val.trim()) ?? 0;
      }
      return 0;
    }

    return PuntoControl(
      id: parseInt(json['id_control'] ?? json['id'] ?? json['id_punto'] ?? json['punto_id']),
      nombre: (json['nombre'] ?? json['name'] ?? '').toString(),
      descripcion: (json['descripcion'] ?? json['description'] ?? '').toString(),
      ubicacion: (json['ubicacion'] ?? json['location'] ?? '').toString(),
      lactitud: parseDouble(json['lactitud'] ?? json['latitud'] ?? json['lat']),
      longitud: parseDouble(json['longitud'] ?? json['lng'] ?? json['lon']),
    );
  }
}
