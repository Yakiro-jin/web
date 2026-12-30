/// Licencia de conducir asociada a un usuario con rol Conductor.
class Licencia {
  final String licencia;
  final String fechav;
  final String tipoLicencia;
  final String username;

  Licencia({
    required this.licencia,
    required this.fechav,
    required this.tipoLicencia,
    required this.username,
  });

  factory Licencia.fromJson(Map<String, dynamic> json) {
    String username = '';
    final usuario = json['usuario'];
    if (usuario is Map) {
      username = (usuario['username'] ?? '').toString();
    }
    if (username.isEmpty) {
      username = (json['username'] ?? '').toString();
    }
    return Licencia(
      licencia: (json['licencia'] ?? '').toString(),
      fechav: (json['fechav'] ?? '').toString(),
      tipoLicencia: (json['tipo_licencia'] ?? '').toString(),
      username: username,
    );
  }
}
